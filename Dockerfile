FROM nvidia/cuda:12.8.0-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    CONDA_DIR=/opt/miniforge3 \
    CONDA_ENV=map2slam \
    CONDA_PREFIX=/opt/miniforge3/envs/map2slam \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    NVIDIA_REQUIRE_CUDA="cuda>=12.1" \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics \
    HF_ENDPOINT=https://hf-mirror.com

ENV PATH=${CONDA_PREFIX}/bin:${CONDA_DIR}/bin:${CUDA_HOME}/bin:${PATH}

# 1. 系统编译工具 + OpenCV/Open3D(含无头 EGL) 运行库 + SSH/tmux 基础工具
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build git curl ca-certificates wget \
    libboost-all-dev libgl1 libegl1 libglib2.0-0 libgomp1 \
    openssh-server tmux vim \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/sshd

# 2. 安装 Miniforge3（conda-forge，无 Anaconda ToS 报错）并创建 Python 3.11 环境
RUN curl -fsSL https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh -o /tmp/miniforge.sh \
    && bash /tmp/miniforge.sh -b -p ${CONDA_DIR} \
    && rm -f /tmp/miniforge.sh \
    && conda create -y -n ${CONDA_ENV} python=3.11 \
    && conda clean -afy

# 3. 固定上游 Map2SLAM commit，拆层安装 PyTorch 2.5.1 (cu121) 与其余依赖（减小跨境推送单层体积）
WORKDIR /opt
RUN git clone https://github.com/robbyant-research/Map2SLAM.git /opt/Map2SLAM \
    && git -C /opt/Map2SLAM checkout --detach 0fa0ffb6517dbdd4ca03e3e1401a7e0caca06c57

WORKDIR /opt/Map2SLAM
RUN python -m pip install --upgrade pip==26.0.1 setuptools==82.0.1 wheel==0.46.3 \
    && python -m pip install --extra-index-url https://download.pytorch.org/whl/cu121 \
       torch==2.5.1+cu121 torchvision==0.20.1+cu121 pyparsing==3.3.2
RUN python -m pip install -e '.[eval,viz]'

# 4. 交叉编译 SageAttention（4090/4090D/L40S sm89 + H20/H100 sm90）并在同层清理中间产物
COPY patch_sage.py /tmp/patch_sage.py
RUN git clone https://github.com/thu-ml/SageAttention.git build/SageAttention \
    && git -C build/SageAttention checkout --detach d1a57a5 \
    && python /tmp/patch_sage.py \
    && rm -f /tmp/patch_sage.py \
    && EXT_PARALLEL=1 TORCH_CUDA_ARCH_LIST="8.9;9.0" MAX_JOBS=2 \
       bash scripts/install/build_sage_attention.sh \
    && rm -rf /opt/Map2SLAM/build/SageAttention /tmp/* /root/.cache/pip

# 5. 编译 GTSAM/RiSAM（GTSAM_BUILD_JOBS=2 防 16GB Runner OOM）并清理构建缓存
RUN GTSAM_BUILD_JOBS=2 \
    bash scripts/install/build_gtsam_bindings.sh \
    && rm -rf /opt/Map2SLAM/build /tmp/* /root/.cache/pip

# 6. 强校验全部原生扩展与运行合同（临时挂 libcuda stub 避免无 GPU 时 bare except 假绿）
RUN ln -s /usr/local/cuda/lib64/stubs/libcuda.so /tmp/libcuda.so.1 \
    && LD_LIBRARY_PATH=/tmp:${LD_LIBRARY_PATH} python -c "\
import torch, cv2, open3d, av, faiss, matplotlib, evo, lingbot_map, map2slam; \
assert '+cu121' in torch.__version__, torch.__version__; \
from sageattention import _qattn_sm80, _qattn_sm89, _qattn_sm90, _fused, sm89_compile, sm90_compile; \
from map2slam.optimization.bindings import require_gtsam_bindings; \
require_gtsam_bindings(); \
import gtsam._map2slam_risam as r; \
g = r.gradient_check(); \
assert g['max_relative_gradient_error'] < 1e-4, g; \
print('Verified all native & Python modules:', torch.__version__, g)" \
    && map2slam verify \
    && rm -f /tmp/libcuda.so.1

# 7. SSH / 交互与非交互登录环境自动激活，兼容 AutoDL / 算家云 / 恒源云 / 智星云
RUN printf 'export PATH=/opt/miniforge3/envs/map2slam/bin:/opt/miniforge3/bin:/usr/local/cuda-12.8/bin:/usr/local/nvidia/bin:$PATH\nexport CONDA_PREFIX=/opt/miniforge3/envs/map2slam\nexport CUDA_HOME=/usr/local/cuda-12.8\nexport LD_LIBRARY_PATH=/usr/local/nvidia/lib:/usr/local/nvidia/lib64:${LD_LIBRARY_PATH}\nexport HF_ENDPOINT=https://hf-mirror.com\n' > /etc/profile.d/map2slam.sh \
    && cat /etc/profile.d/map2slam.sh >> /root/.bashrc \
    && printf 'PATH="/opt/miniforge3/envs/map2slam/bin:/opt/miniforge3/bin:/usr/local/cuda-12.8/bin:/usr/local/nvidia/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"\nCONDA_PREFIX="/opt/miniforge3/envs/map2slam"\nCUDA_HOME="/usr/local/cuda-12.8"\nLD_LIBRARY_PATH="/usr/local/nvidia/lib:/usr/local/nvidia/lib64"\nHF_ENDPOINT="https://hf-mirror.com"\n' > /etc/environment \
    && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config \
    && ln -sfn /opt/Map2SLAM/weights /root/weights \
    && ln -sfn /opt/Map2SLAM/configs /root/configs

CMD ["/bin/bash"]

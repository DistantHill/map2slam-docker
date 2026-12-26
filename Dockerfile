FROM nvidia/cuda:12.8.0-devel-ubuntu22.04
ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    CONDA_DIR=/opt/miniforge3 \
    CONDA_ENV=map2slam \
    CONDA_PREFIX=/opt/miniforge3/envs/map2slam \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1
ENV PATH=${CONDA_PREFIX}/bin:${CONDA_DIR}/bin:${CUDA_HOME}/bin:${PATH}
# 1. 系统编译工具 + OpenCV/Open3D 运行库 + 跨平台 SSH/tmux 基础工具
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build git curl ca-certificates wget \
    libboost-all-dev libgl1 libglib2.0-0 libgomp1 \
    openssh-server tmux vim \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/sshd
# 2. 安装 Miniforge3（走 conda-forge，无 Anaconda ToS 报错）并创建 Python 3.11 环境
RUN curl -fsSL https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh -o /tmp/miniforge.sh \
    && bash /tmp/miniforge.sh -b -p ${CONDA_DIR} \
    && rm -f /tmp/miniforge.sh \
    && conda create -y -n ${CONDA_ENV} python=3.11 \
    && conda clean -afy
# 3. 克隆 Map2SLAM 并安装 PyTorch 2.5.1 (cu121) + 全部依赖
WORKDIR /opt
RUN git clone --depth 1 https://github.com/robbyant-research/Map2SLAM.git /opt/Map2SLAM
WORKDIR /opt/Map2SLAM
RUN python -m pip install --upgrade pip==26.0.1 setuptools==82.0.1 wheel==0.46.3 \
    && python -m pip install --extra-index-url https://download.pytorch.org/whl/cu121 \
       torch==2.5.1+cu121 torchvision==0.20.1+cu121 pyparsing==3.3.2 \
    && python -m pip install -e '.[eval,viz]'
# 4. 交叉编译 SageAttention（目标 4090/4090D/L40S sm89 + H20/H100 sm90）和 GTSAM/RiSAM
# 先预检出 d1a57a5 并用 patch_sage.py 修复两处上游问题：
#   a) sage_current_stream.patch 缺少行尾空格导致 git apply 失败
#   b) SageAttention setup.py 把 compute_89 也传给了仅 Hopper 支持的 _qattn_sm90
COPY patch_sage.py /tmp/patch_sage.py
RUN git clone https://github.com/thu-ml/SageAttention.git build/SageAttention \
    && git -C build/SageAttention checkout --detach d1a57a5 \
    && python /tmp/patch_sage.py \
    && rm -f /tmp/patch_sage.py \
    && TORCH_CUDA_ARCH_LIST="8.9;9.0" MAX_JOBS=2 \
    bash scripts/install/build_sage_attention.sh
RUN GTSAM_BUILD_JOBS=3 \
    bash scripts/install/build_gtsam_bindings.sh \
    && rm -rf /opt/Map2SLAM/build /tmp/* /root/.cache/pip
# 5. 静态导入验证（无 GPU 时先校验扩展和 Python 包都齐）
RUN python -c "import torch, sageattention, gtsam, map2slam; print('Map2SLAM image ready:', torch.__version__)"
# 登录 shell 自动激活环境
RUN echo 'export PATH=/opt/miniforge3/envs/map2slam/bin:/opt/miniforge3/bin:/usr/local/cuda-12.8/bin:$PATH' >> /root/.bashrc \
    && echo 'export CONDA_PREFIX=/opt/miniforge3/envs/map2slam' >> /root/.bashrc
CMD ["/bin/bash"]

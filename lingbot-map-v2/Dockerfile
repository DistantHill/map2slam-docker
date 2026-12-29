FROM nvidia/cuda:12.8.0-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    CONDA_DIR=/opt/miniforge3 \
    CONDA_ENV=lingbot-map2 \
    CONDA_PREFIX=/opt/miniforge3/envs/lingbot-map2 \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics \
    HF_ENDPOINT=https://hf-mirror.com

ENV PATH=${CONDA_PREFIX}/bin:${CONDA_DIR}/bin:${CUDA_HOME}/bin:${PATH}

# 1. System build tools + OpenCV/Open3D/Viser/FFmpeg runtime libs + SSH/tmux
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build git curl ca-certificates wget pkg-config \
    libgl1 libegl1 libglib2.0-0 libgomp1 \
    libx11-6 libxext6 libxrender1 libsm6 ffmpeg \
    openssh-server tmux vim \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/sshd

# 2. Install Miniforge3 and create Python 3.11 env
RUN curl -fsSL https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh -o /tmp/miniforge.sh \
    && bash /tmp/miniforge.sh -b -p ${CONDA_DIR} \
    && rm -f /tmp/miniforge.sh \
    && conda create -y -n ${CONDA_ENV} python=3.11 git \
    && conda clean -afy

# 3. Clone LingBot-Map 2.0 (latest main, without baking model weights)
WORKDIR /opt
RUN git clone --depth 1 https://github.com/Robbyant/lingbot-map-v2.git /opt/LingBot-Map-v2

# 4. Install PyTorch 2.8.0+cu128 in a separate layer for cleaner ACR pushes
WORKDIR /opt/LingBot-Map-v2
RUN python -m pip install --upgrade pip setuptools wheel \
    && python -m pip install --no-cache-dir torch==2.8.0 --index-url https://download.pytorch.org/whl/cu128

# 5. Install lingbot-map2-streaming[benchmark,vis] (keep default CPU onnxruntime)
RUN python -m pip install --no-cache-dir -e ".[benchmark,vis]" \
    && rm -rf /tmp/* /root/.cache/pip

# 6. Lightweight GPU-less build-time smoke check
RUN python -c "import importlib.metadata as md, torch, cv2, einops, huggingface_hub, safetensors, scipy, open3d, yaml, viser, matplotlib, onnxruntime, trimesh, imageio_ffmpeg, lingbot_map2; assert torch.__version__.startswith('2.8.0'), torch.__version__; assert torch.version.cuda is not None, torch.version.cuda; print('Verified:', torch.__version__, 'cuda:', torch.version.cuda, 'flashinfer-python:', md.version('flashinfer-python'), 'ort:', onnxruntime.__version__, 'open3d:', open3d.__version__, 'viser:', viser.__version__)"

# 7. Auto-activate env in interactive and SSH shells
RUN printf 'export PATH=%s/bin:%s/bin:%s/bin:$PATH\nexport CONDA_PREFIX=%s\nexport CUDA_HOME=%s\nexport HF_ENDPOINT=https://hf-mirror.com\n' "${CONDA_PREFIX}" "${CONDA_DIR}" "${CUDA_HOME}" "${CONDA_PREFIX}" "${CUDA_HOME}" > /etc/profile.d/lingbot-map2.sh \
    && cat /etc/profile.d/lingbot-map2.sh >> /root/.bashrc \
    && printf 'source %s/etc/profile.d/conda.sh && conda activate %s\n' "${CONDA_DIR}" "${CONDA_ENV}" >> /root/.bashrc \
    && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config

WORKDIR /opt/LingBot-Map-v2
CMD ["/bin/bash"]

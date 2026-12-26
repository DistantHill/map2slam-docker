FROM nvidia/cuda:12.8.0-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    CONDA_DIR=/opt/miniforge3 \
    CONDA_ENV=lingbot-navi \
    CONDA_PREFIX=/opt/miniforge3/envs/lingbot-navi \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    TORCH_CUDA_ARCH_LIST="8.9;12.0" \
    FORCE_CUDA=1 \
    MAX_JOBS=4 \
    CMAKE_BUILD_PARALLEL_LEVEL=4

ENV PATH=${CONDA_PREFIX}/bin:${CONDA_DIR}/bin:${CUDA_HOME}/bin:${PATH}

# 1. System build tools + OpenGL/EGL headers for Habitat-Sim + SSH/tmux
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build git curl ca-certificates wget pkg-config \
    libgl1-mesa-dev libegl1-mesa-dev libgl1 libglib2.0-0 libgomp1 \
    openssh-server tmux vim \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/sshd

# 2. Install Miniforge3 and create Python 3.10 env
RUN curl -fsSL https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh -o /tmp/miniforge.sh \
    && bash /tmp/miniforge.sh -b -p ${CONDA_DIR} \
    && rm -f /tmp/miniforge.sh \
    && conda create -y -n ${CONDA_ENV} python=3.10 git \
    && conda clean -afy

# 3. Clone LingBot-Navi and install PyTorch 2.8.0+cu128 + requirements (incl. nvdiffrast, gsplat, lingbot-map)
WORKDIR /opt
RUN git clone --depth 1 https://github.com/Robbyant/lingbot-navi.git /opt/LingBot-Navi

WORKDIR /opt/LingBot-Navi
RUN pip install torch==2.8.0 torchvision==0.23.0 --index-url https://download.pytorch.org/whl/cu128 \
    && pip install "setuptools>=61" wheel ninja \
    && pip install --no-build-isolation -r requirements.txt

# 4. Build and install pinned headless Habitat-Sim 0.3.3
RUN python -c "import install; install.install_habitat()" \
    && rm -rf /opt/LingBot-Navi/third_party/.habitat-build /tmp/* \
    && conda clean -afy

# 5. Auto-activate env in interactive shells
RUN echo "source ${CONDA_DIR}/etc/profile.d/conda.sh && conda activate ${CONDA_ENV}" >> /root/.bashrc

WORKDIR /opt/LingBot-Navi
CMD ["/bin/bash"]

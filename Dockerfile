FROM ubuntu:26.04

# System dependencies
RUN apt-get update && apt-get install -y \
    python3 \
    python3-pip \
    python-is-python3 \
    curl \
    ca-certificates \
    git \
    xz-utils \
    libxcursor1 \
    libx11-xcb1 \
    libxi6 \
    libxrandr2 \
    libxinerama1 \
    libxkbcommon-x11-0 \
    libgl1 \
    libegl1 \
    libwayland-egl1\
    locales \
    sudo \
    && locale-gen en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

# Locale configuration
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

ENV LIBGL_ALWAYS_SOFTWARE=1
ENV PDK=ihp-sg13cmos5l

# Enable sudo for the ubuntu user
RUN usermod -aG sudo ubuntu \
    && echo "ubuntu ALL=(ALL) NOPASSWD:ALL" \
       > /etc/sudoers.d/ubuntu \
    && chmod 0440 /etc/sudoers.d/ubuntu

# Install Nix
COPY install-nix.sh /tmp/install-nix.sh
RUN bash /tmp/install-nix.sh

# Nix configuration
ENV PATH="/nix/var/nix/profiles/default/bin:${PATH}"
ENV NIX_REMOTE="daemon"

# --------------------------------------------------
# OSS CAD Suite
# --------------------------------------------------

ARG OSS_CAD_VERSION=2026-09-30

RUN set -eux; \
    OSS_CAD_DATE="$(echo "$OSS_CAD_VERSION" | tr -d '-')"; \
    OSS_CAD_URL="https://github.com/YosysHQ/oss-cad-suite-build/releases/download/${OSS_CAD_VERSION}/oss-cad-suite-linux-x64-${OSS_CAD_DATE}.tgz"; \
    curl -fL --retry 3 "$OSS_CAD_URL" -o /tmp/oss-cad-suite.tgz; \
    mkdir -p /opt; \
    tar -xzf /tmp/oss-cad-suite.tgz -C /opt; \
    test -d /opt/oss-cad-suite/bin; \
    rm /tmp/oss-cad-suite.tgz

ENV PATH="/opt/oss-cad-suite/bin:${PATH}"

# Install Bender for Linux x86-64
ARG BENDER_VERSION=0.32.1

RUN set -eu; \
    archive="bender-x86_64-unknown-linux-gnu.tar.xz"; \
    url="https://github.com/pulp-platform/bender/releases/download/v${BENDER_VERSION}"; \
    tmp_dir="$(mktemp -d)"; \
    cd "$tmp_dir"; \
    curl -fsSL --retry 3 -O "${url}/${archive}"; \
    curl -fsSL --retry 3 -O "${url}/${archive}.sha256"; \
    sha256sum -c "${archive}.sha256"; \
    tar -xJf "$archive"; \
    install -m 0755 bender-x86_64-unknown-linux-gnu/bender /usr/local/bin/bender; \
    cd /; \
    rm -rf "$tmp_dir"

# RISC-V cross compiler for Croc firmware, lz4 headers for Verilator FST traces
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc-riscv64-unknown-elf \
    liblz4-dev \
    && rm -rf /var/lib/apt/lists/*

# --------------------------------------------------
# OpenXC7
# --------------------------------------------------

RUN git clone https://github.com/openXC7/toolchain-installer.git && \
    cd toolchain-installer && \
    INSTALL_PREFIX=/opt/openxc7 \
    ./toolchain-sources-builder.sh nextpnr prjxray fpga-as

ENV PATH="/opt/openxc7/venv/bin:/opt/openxc7/bin:${PATH}" \
    NEXTPNR_XILINX_DIR="/opt/openxc7" \
    NEXTPNR_XILINX_PYTHON_DIR="/opt/openxc7/lib/python" \
    PRJXRAY_DB_DIR="/opt/openxc7/share/nextpnr/prjxray-db"

# Generate Xilinx Artix-7 chip database
RUN mkdir -p /opt/openxc7/chipdb && \
    python3 \
        "${NEXTPNR_XILINX_DIR}/share/nextpnr/himbaechel/uarch/xilinx/gen/xilinx_gen.py" \
        --xray "${PRJXRAY_DB_DIR}/artix7" \
        --device xc7a100t \
        --bba /opt/openxc7/chipdb/xc7a100tcsg324.bba

# Convert BBA to binary chip database
RUN bbasm \
    --l /opt/openxc7/chipdb/xc7a100tcsg324.bba \
    /opt/openxc7/chipdb/xc7a100tcsg324.bin

# Container startup
COPY start-container.sh /usr/local/bin/start-container.sh
RUN chmod +x /usr/local/bin/start-container.sh

USER root

ENTRYPOINT ["/usr/local/bin/start-container.sh"]

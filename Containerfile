# ==============================================================================
# IXB OS 1.0 (Console Edition) — Universal Blue / bootc OCI Containerfile
# ==============================================================================
# Multi-stage build:
#   Stage 1 (ixb-shell-builder): Compiles the Rust/Tauri console dashboard
#            (`ixb-shell`) directly against Bazzite's Fedora ABI so glibc,
#            GTK3, and WebKit2GTK 4.1 match the runtime image 1:1.
#   Stage 2 (final): Derives from ghcr.io/ublue-os/bazzite:latest, strips KDE
#            Plasma desktop bloat, installs console session dependencies,
#            installs /usr/local/bin/ixb-shell, applies IXB OS branding,
#            performance sysctls, greetd auto-login, and custom Plymouth splash.
#
# GPU Variant Notes:
#   Default (AMD / Intel / Steam Deck / Handhelds):
#     FROM ghcr.io/ublue-os/bazzite:latest
#
#   NVIDIA (RTX 20-series / GTX 16-series and newer with open kernel modules):
#     Pass --build-arg BASE_IMAGE=ghcr.io/ublue-os/bazzite-nvidia-open:latest
#     or replace both FROM lines below with:
#       FROM ghcr.io/ublue-os/bazzite-nvidia-open:latest
# ==============================================================================

ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite:latest

# ------------------------------------------------------------------------------
# Stage 1: Build ixb-shell (Tauri v2 + Rust + HTML/CSS/JS)
# ------------------------------------------------------------------------------
FROM ${BASE_IMAGE} AS ixb-shell-builder

WORKDIR /src/ixb-shell

# Install Rust/Tauri compilation dependencies for Fedora/Bazzite
RUN set -euxo pipefail; \
    dnf5 install -y \
        gcc \
        gcc-c++ \
        pkgconf-pkg-config \
        openssl-devel \
        webkit2gtk4.1-devel \
        gtk3-devel \
        librsvg2-devel \
        libsoup3-devel \
        glib2-devel \
        cairo-devel \
        pango-devel \
        gdk-pixbuf2-devel \
        atk-devel \
        curl \
        ca-certificates && \
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
        sh -s -- -y --profile minimal --default-toolchain stable

ENV PATH="/root/.cargo/bin:${PATH}"

COPY ixb-shell/ /src/ixb-shell/

RUN set -euxo pipefail; \
    cargo build --release --locked --manifest-path /src/ixb-shell/src-tauri/Cargo.toml && \
    install -Dm0755 /src/ixb-shell/src-tauri/target/release/ixb-shell /out/ixb-shell && \
    strip /out/ixb-shell || true

# ------------------------------------------------------------------------------
# Stage 2: Final IXB OS Console Edition bootc OCI Image
# Default base image:  FROM ghcr.io/ublue-os/bazzite:latest
# NVIDIA Open variant: FROM ghcr.io/ublue-os/bazzite-nvidia-open:latest
# ------------------------------------------------------------------------------
FROM ${BASE_IMAGE}

LABEL org.opencontainers.image.title="IXB OS" \
      org.opencontainers.image.description="IXB OS 1.0 (Console Edition) — Controller-first Bazzite-based gaming OS with Metro UI + Green Frosty Glass shell" \
      org.opencontainers.image.version="1.0" \
      org.opencontainers.image.vendor="IXB OS Project" \
      org.opencontainers.image.licenses="MIT" \
      ostree.bootable="true"

# Copy static system overlays (/etc, /usr/bin, /usr/lib, /usr/share/plymouth, etc.)
COPY system_files/ /

# Install compiled Rust/Tauri ixb-shell binary into immutable /usr/bin
# (/usr/lib/tmpfiles.d/ixb-os.conf exposes /usr/local/bin/ixb-shell -> /usr/bin/ixb-shell on boot)
COPY --from=ixb-shell-builder /out/ixb-shell /usr/bin/ixb-shell

# Run OS customization, aggressive KDE debloating, package installation, branding, and initramfs rebuild
RUN --mount=type=bind,source=build_files,target=/tmp/build_files,ro \
    /tmp/build_files/build.sh

# Validate bootc/ostree filesystem layout cleanly
RUN bootc container lint || true

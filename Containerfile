# Build arguments
ARG COREOS_VERSION
ARG FEDORA_VERSION
ARG REGISTRY=${REGISTRY:-quay.io/fedora/fedora-coreos}
ARG UCORE_STREAM=${UCORE_STREAM:-stable}

# akmods from ublue-os/akmods
ARG AKMODS_NVIDIA="ghcr.io/ublue-os/akmods-nvidia-open:coreos-${UCORE_STREAM}-${FEDORA_VERSION}"
ARG AKMODS_ZFS="ghcr.io/ublue-os/akmods-zfs:coreos-${UCORE_STREAM}-${FEDORA_VERSION}"
FROM ${AKMODS_NVIDIA} AS akmods-nvidia
FROM ${AKMODS_ZFS} AS akmods-zfs


FROM docker.io/library/ubuntu:latest AS ctx
ARG ROOT=${ROOT:-automatos-server}
COPY ./$ROOT/configure.sh /
RUN apt-get update \
    && apt-get -y install curl \
    && curl --fail --retry 15 --retry-all-errors -sSL https://raw.githubusercontent.com/ublue-os/ucore/refs/heads/main/ucore/cleanup.sh -o /cleanup.sh \
    && curl --fail --retry 15 --retry-all-errors -sSL https://raw.githubusercontent.com/ublue-os/ucore/refs/heads/main/ucore/install-ucore-minimal.sh -o /install-ucore-minimal.sh \
    && curl --fail --retry 15 --retry-all-errors -sSL https://raw.githubusercontent.com/ublue-os/ucore/refs/heads/main/ucore/install-ucore-minimal-nvidia.sh -o /install-nvidia.sh \
    && curl --fail --retry 15 --retry-all-errors -sSL https://raw.githubusercontent.com/ublue-os/ucore/refs/heads/main/ucore/fix-coreos-selinux-policy.sh -o /fix-coreos-selinux-policy.sh \
    && sed -n '1,/^##\s*ALWAYS:\s*install regular packages/p' /install-ucore-minimal.sh > /install.sh \
    && rm /install-ucore-minimal.sh \
    && chmod +x /install.sh /install-nvidia.sh /cleanup.sh /fix-coreos-selinux-policy.sh /configure.sh


FROM ${REGISTRY}:${COREOS_VERSION}

# Build arguments
ARG COREOS_VERSION
ARG CONFIG=${CONFIG:-pow}
ARG DEBUG=${DEBUG:-false}
ARG KERNEL_FLAVOR=${KERNEL_FLAVOR:-}
ARG INSTALL_NVIDIA=${INSTALL_NVIDIA:-false}
ARG NVIDIA_FLAVOR=${NVIDIA_FLAVOR:-nvidia-open}
ARG NVIDIA_TAG=${NVIDIA_TAG:-}
ARG UCORE_STREAM=${UCORE_STREAM:-stable}
ARG ROOT=${ROOT:-automatos-server}

# Copy configuration files to image.
COPY $ROOT/etc/ /etc/
COPY $ROOT/usr/ /usr/

RUN --mount=type=cache,dst=/var/cache/libdnf5 \
    --mount=type=cache,dst=/var/cache/rpm-ostree \
    --mount=type=bind,from=akmods-nvidia,src=/rpms,dst=/tmp/rpms/akmods-nvidia \
    --mount=type=bind,from=akmods-zfs,src=/rpms,dst=/tmp/rpms/akmods-zfs \
    --mount=type=bind,from=akmods-zfs,src=/kernel-rpms,dst=/tmp/rpms/kernel \
    --mount=type=bind,from=ctx,src=/,dst=/ctx \
    --mount=type=bind,src=.config/,dst=/.config,Z \
    /ctx/install.sh \
    && if [ "$INSTALL_NVIDIA" = "true" ]; then \
        /ctx/install-nvidia.sh; \
        systemctl preset nvidia-cdi-refresh.service nvidia-cdi-refresh.path nvidia-persistenced.service; \
    fi \
    && /ctx/configure.sh \
    && /ctx/cleanup.sh

RUN ["bootc", "container", "lint"]

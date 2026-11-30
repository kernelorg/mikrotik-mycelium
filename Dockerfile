# Mycelium for RouterOS containers (arm64, arm/v7, amd64).
#
# The build stage runs on the build host's architecture (--platform=$BUILDPLATFORM)
# and cross-compiles a static musl binary with cargo-zigbuild, so no QEMU is
# needed. The runtime image is busybox:musl (~1 MB) plus that binary.

ARG RUST_VERSION=1.100
ARG BUSYBOX_VERSION=1.37.0

FROM --platform=$BUILDPLATFORM docker.io/library/rust:${RUST_VERSION}-slim-bookworm AS build
ARG MYCELIUM_VERSION
ARG TARGETARCH
ARG TARGETVARIANT
RUN apt-get update \
 && apt-get install -y --no-install-recommends git python3-pip ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && pip install --no-cache-dir --break-system-packages ziglang==0.17.1 cargo-zigbuild==0.24.1
WORKDIR /src
RUN test -n "$MYCELIUM_VERSION" || { echo "MYCELIUM_VERSION build-arg is required" >&2; exit 1; } \
 && git -c advice.detachedHead=false clone --depth 1 --branch "v${MYCELIUM_VERSION}" \
        https://github.com/threefoldtech/mycelium.git .
RUN case "${TARGETARCH}${TARGETVARIANT}" in \
        amd64) t=x86_64-unknown-linux-musl ;; \
        arm64) t=aarch64-unknown-linux-musl ;; \
        armv7) t=armv7-unknown-linux-musleabihf ;; \
        *) echo "unsupported platform ${TARGETARCH}${TARGETVARIANT}" >&2; exit 1 ;; \
    esac \
 && echo "$t" >/rust-target \
 && rustup target add "$t"
RUN cd myceliumd \
 && cargo fetch --locked --target "$(cat /rust-target)"
# Upstream release profile: lto = "fat", codegen-units = 1. Strip on top.
RUN cd myceliumd \
 && CARGO_PROFILE_RELEASE_STRIP=true cargo zigbuild --release --locked --target "$(cat /rust-target)" \
 && mkdir -p /out \
 && cp "target/$(cat /rust-target)/release/mycelium" /out/mycelium \
 && ls -l /out

# Bare binary, used for the release archives: docker buildx build --target binaries
FROM scratch AS binaries
COPY --from=build /out/ /

FROM docker.io/library/busybox:${BUSYBOX_VERSION}-musl
ARG MYCELIUM_VERSION
LABEL org.opencontainers.image.title="mikrotik-mycelium" \
      org.opencontainers.image.description="Mycelium IPv6 overlay network node, small image for MikroTik RouterOS containers" \
      org.opencontainers.image.source="https://github.com/kernelorg/mikrotik-mycelium" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${MYCELIUM_VERSION}"
COPY --from=build /out/mycelium /usr/bin/mycelium
COPY --chmod=0755 entrypoint.sh /usr/bin/entrypoint.sh
VOLUME ["/var/lib/mycelium"]
EXPOSE 9651/tcp 9651/udp
ENTRYPOINT ["/usr/bin/entrypoint.sh"]

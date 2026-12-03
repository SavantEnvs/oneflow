# syntax=docker/dockerfile:1.7
#
# Commit image for OneFlow. Only the runtime-free parsing subset of OneFlow is built (see
# mayhem/build.sh): the full framework core is ~1,500 TUs on ~17 downloaded CMake ExternalProjects,
# far over the 450 s graded-rebuild limit. Its dependencies come from apt, plus the one header-only
# library apt lacks (Oneflow-Inc/half), cached under /opt/toolchains/deps.
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

USER root
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends \
        libprotobuf-dev protobuf-compiler libgoogle-glog-dev nlohmann-json3-dev libfmt-dev \
        libopencv-dev libjpeg-dev libhwloc-dev llvm-19-dev libgtest-dev unzip curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# half.hpp (header-only; upstream's cmake/third_party/half.cmake downloads this exact archive,
# MD5 30b0dc289729f9e85ddf6995f2e6968f).
ARG HALF_VER=2.1.0-fix-cuda-raise
ARG HALF_SHA256=7e6e33c188e63e03b9e137dabec25f9de7460f8684d8dce4d4e5df3aff022c24
RUN d=/opt/toolchains/deps/half-${HALF_VER} && mkdir -p "$d/src" "$d/include" \
 && curl -fsSL -o /tmp/half.zip https://github.com/Oneflow-Inc/half/archive/refs/tags/v${HALF_VER}.zip \
 && echo "${HALF_SHA256}  /tmp/half.zip" | sha256sum -c - \
 && unzip -q /tmp/half.zip -d /tmp/half && cp -a /tmp/half/half-${HALF_VER}/. "$d/src/" \
 && cp "$d/src/include/half.hpp" "$d/include/" \
 && rm -rf /tmp/half /tmp/half.zip && chmod -R a+rX "$d"

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh — repo ships no functional tests"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem

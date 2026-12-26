FROM amazonlinux:2023 AS robotstxt-builder

RUN dnf install -y gcc-c++ libstdc++-static make cmake git binutils && dnf clean all

# Google's robots.txt parser and matcher (RFC 9309), pinned to a commit.
# v1.0.0-19-g22b355f (2026-04-01).
ARG ROBOTSTXT_REF=22b355ff855419e6a3ff8ff09c0ad7fdb17116f9
RUN git clone https://github.com/google/robotstxt.git /src \
    && cd /src \
    && git checkout "${ROBOTSTXT_REF}"

# Upstream links the CLI against both the shared and the static library, so the
# binary would need librobots.so at run time. Link it against the static
# library only (abseil comes in transitively as static archives) and link the
# C++ runtime statically, so the binary depends on glibc alone.
RUN cd /src \
    && sed -i 's/^TARGET_LINK_LIBRARIES(robots-main ${LIBROBOTS_LIBS})$/TARGET_LINK_LIBRARIES(robots-main robots-static)/' CMakeLists.txt \
    && grep -q '^TARGET_LINK_LIBRARIES(robots-main robots-static)$' CMakeLists.txt

RUN mkdir /src/build && cd /src/build \
    && cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DROBOTS_BUILD_TESTS=OFF \
        -DCMAKE_EXE_LINKER_FLAGS="-static-libstdc++ -static-libgcc" \
    && make -j"$(nproc)" robots-main

# Installed as robotstxt (upstream names it robots). Keep the license with the
# binary (Apache-2.0).
RUN mkdir -p /opt/bin /opt/share/licenses/robotstxt \
    && cp /src/build/robots /opt/bin/robotstxt \
    && strip /opt/bin/robotstxt \
    && cp /src/LICENSE /opt/share/licenses/robotstxt/LICENSE

# Fail the build if the binary needs anything beyond glibc.
RUN ldd /opt/bin/robotstxt \
    && ! ldd /opt/bin/robotstxt | grep -vE 'linux-vdso|libc\.so|libm\.so|ld-linux|libpthread|libdl|librt' | grep -q .

FROM scratch
COPY --from=robotstxt-builder /opt /opt

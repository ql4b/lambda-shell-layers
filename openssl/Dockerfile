FROM amazonlinux:2023 AS openssl-builder

# provided.al2023 ships libssl.so.3 and libcrypto.so.3 (curl links against
# them), the OpenSSL config and the provider modules, but not the openssl
# command. The layer adds only the command, taken from the Amazon Linux 2023
# package, so it runs on the libraries the runtime already has.
RUN dnf install -y openssl binutils && dnf clean all

RUN mkdir -p /opt/bin /opt/share/licenses/openssl \
    && cp /usr/bin/openssl /opt/bin/openssl \
    && strip /opt/bin/openssl \
    && cp /usr/share/licenses/openssl/LICENSE.txt /opt/share/licenses/openssl/LICENSE.txt \
    && rpm -q openssl > /opt/share/licenses/openssl/VERSION

# Fail the build if the binary needs a library provided.al2023 does not have
# (it has glibc, zlib, libssl and libcrypto).
RUN ldd /opt/bin/openssl \
    && ! ldd /opt/bin/openssl | grep -vE 'linux-vdso|libc\.so|ld-linux|libz\.so|libssl\.so\.3|libcrypto\.so\.3' | grep -q .

FROM scratch
COPY --from=openssl-builder /opt /opt

#!/bin/bash

set -e

LAYER_NAME="openssl"
LAYER_DIR="layer"

ARCH=${ARCH:-$(uname -m)}
if [[ "$ARCH" == "x86_64" ]]; then
    PLATFORM="linux/amd64"
else
    PLATFORM="linux/arm64"
fi

echo "Building $LAYER_NAME layer for $PLATFORM..."

# Clean previous builds
rm -rf "$LAYER_DIR" *.zip
mkdir -p "$LAYER_DIR"

# Build Docker image and extract /opt
docker build --platform $PLATFORM -t lambda-layer-$LAYER_NAME .

CONTAINER_ID=$(docker create --platform $PLATFORM lambda-layer-$LAYER_NAME true)
docker cp "$CONTAINER_ID:/opt" "$LAYER_DIR/"
docker rm "$CONTAINER_ID"

# Create layer zip (zip from inside opt/ so paths are relative to /opt)
cd "$LAYER_DIR/opt"
zip -r ../../$LAYER_NAME-layer.zip .
cd ../..

echo "✓ Layer built: $LAYER_NAME-layer.zip"
echo "✓ Size: $(du -h $LAYER_NAME-layer.zip | cut -f1)"

# Test the extracted layer on the Lambda provided.al2023 image itself, since
# the binary relies on the runtime's libssl/libcrypto. The checks are the
# operations a Web Bot Auth signer needs: Ed25519 signing of a raw message
# (pkeyutl -rawin) checked against RFC 8032, a key built from a raw 32-byte seed, SHA-256, base64 and
# random bytes.
echo "Testing openssl..."
docker run --platform $PLATFORM --rm \
    -v "$(pwd)/$LAYER_DIR/opt:/opt:ro" \
    --entrypoint /bin/sh \
    public.ecr.aws/lambda/provided:al2023 \
    -c '
      set -e
      export PATH=/opt/bin:$PATH
      [ "$(command -v openssl)" = /opt/bin/openssl ] || { echo "✗ openssl not on PATH from /opt/bin"; exit 1; }
      openssl version | grep -qE "^OpenSSL 3\." || { echo "✗ not OpenSSL 3: $(openssl version)"; exit 1; }
      echo "  ok  $(openssl version)"
      cd /tmp
      hex2bin() { printf "%b" "$(printf "%s" "$1" | sed "s/../\\\\x&/g")"; }

      # Ed25519 private key from a raw seed (PKCS#8 DER prefix + 32 bytes),
      # as a signer does with a JWK "d" value.
      seed=$(openssl rand -hex 32)
      hex2bin "302e020100300506032b657004220420$seed" > key.der
      openssl pkey -inform DER -in key.der -out key.pem
      openssl pkey -in key.pem -pubout -out pub.pem
      echo "  ok  Ed25519 key from raw seed"

      printf "%s" "\"@target-uri\": https://example.com/" > base.txt
      openssl pkeyutl -sign -inkey key.pem -rawin -in base.txt -out sig.bin
      [ "$(wc -c < sig.bin)" = 64 ] || { echo "✗ signature is not 64 bytes"; exit 1; }
      openssl pkeyutl -verify -pubin -inkey pub.pem -rawin -in base.txt -sigfile sig.bin >/dev/null
      echo "  ok  pkeyutl -rawin sign and verify"

      printf "%s" "\"@target-uri\": https://example.com/other" > other.txt
      if openssl pkeyutl -verify -pubin -inkey pub.pem -rawin -in other.txt -sigfile sig.bin >/dev/null 2>&1; then
        echo "✗ signature verified for a different message"; exit 1
      fi
      echo "  ok  signature rejected for a different message"

      # RFC 8032 section 7.1, test 2 (one-byte message 0x72): known key and
      # signature. (pkeyutl -rawin cannot sign an empty message, so not test 1.)
      hex2bin 302e020100300506032b6570042204204ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb > v2.der
      openssl pkey -inform DER -in v2.der -out v2.pem
      hex2bin 72 > v2.msg
      got=$(openssl pkeyutl -sign -inkey v2.pem -rawin -in v2.msg | od -An -v -tx1 | tr -d " \n")
      want=92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00
      [ "$got" = "$want" ] || { echo "✗ RFC 8032 test 2: got $got"; exit 1; }
      echo "  ok  RFC 8032 test 2 (known signature)"

      [ "$(printf abc | openssl dgst -sha256 -binary | openssl base64 -A)" = "ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0=" ] || { echo "✗ sha256/base64"; exit 1; }
      [ "$(printf "%s" "YWJj" | openssl base64 -d -A)" = abc ] || { echo "✗ base64 -d"; exit 1; }
      echo "  ok  dgst -sha256, base64 encode and decode"
      echo "✓ openssl test passed"
    '

#!/bin/bash

set -e

LAYER_NAME="robotstxt"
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

# Test the extracted layer on a clean Amazon Linux 2023 (the provided.al2023
# base): exit 0 = allowed, 1 = disallowed. The last two cases are ones a naive
# matcher gets wrong (misspelled directive, byte-order mark).
echo "Testing robotstxt..."
docker run --platform $PLATFORM --rm \
    -v "$(pwd)/$LAYER_DIR/opt:/opt:ro" \
    amazonlinux:2023 \
    /bin/sh -c '
      set -e
      check() { # robots-content url want(0|1) label
        printf "%b" "$1" > /tmp/robots.txt
        set +e; /opt/bin/robotstxt /tmp/robots.txt cloudless-atlas "$2" >/dev/null; rc=$?; set -e
        [ "$rc" = "$3" ] || { echo "✗ $4: exit $rc, want $3"; exit 1; }
        echo "  ok  $4"
      }
      check "User-agent: *\nDisallow: /private\n" https://example.com/private/x 1 "disallowed path"
      check "User-agent: *\nDisallow: /private\n" https://example.com/public 0 "allowed path"
      check "User-agent: cloudless-atlas\nDisallow: /\n\nUser-agent: *\nAllow: /\n" https://example.com/x 1 "own group wins over *"
      check "User-agent: *\nDisalow: /typo\n" https://example.com/typo 1 "misspelled Disallow still applies"
      check "\xef\xbb\xbfUser-agent: *\nDisallow: /bom\n" https://example.com/bom 1 "byte-order mark"
      echo "✓ robotstxt test passed"
    '

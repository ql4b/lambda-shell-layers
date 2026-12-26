# openssl Layer

> The `openssl` command for Lambda shell functions

The `provided.al2023` runtime ships the OpenSSL 3 libraries (`libssl.so.3`, `libcrypto.so.3`, which curl uses), the OpenSSL config and the provider modules, but not the `openssl` command. This layer adds only the command, taken from the Amazon Linux 2023 `openssl` package, so a shell function can sign, hash, encode and generate random values with the same libraries curl already uses.

Typical use: Ed25519 request signing (for example Web Bot Auth / RFC 9421 HTTP Message Signatures), SHA-256 digests, base64, random nonces.

## Usage

```bash
#!/bin/bash
# Ed25519 signature over a signature base. pkeyutl -rawin reads the message
# from a regular file (not a pipe) and cannot sign an empty message.
sign() { # key.pem message-file -> base64 signature
  openssl pkeyutl -sign -inkey "$1" -rawin -in "$2" | openssl base64 -A
}

printf '%s' "$signature_base" > /tmp/base.txt
sig="$(sign /tmp/key.pem /tmp/base.txt)"

# SHA-256, base64url without padding
printf '%s' "$data" | openssl dgst -sha256 -binary | openssl base64 -A | tr -d '=' | tr '+/' '-_'

# Random nonce
openssl rand -base64 32
```

### With Terraform

```hcl
module "openssl" {
  source     = "git::https://github.com/ql4b/terraform-aws-lambda-layer.git?ref=v1.2.0"
  name       = "openssl"
  source_url = "https://github.com/ql4b/lambda-shell-layers/releases/download/<version>/openssl-arm64-layer.zip"
}

resource "aws_lambda_function" "handler" {
  layers = [module.openssl.layer_arn]

  environment {
    variables = {
      PATH = "/opt/bin:/usr/local/bin:/usr/bin:/bin"
    }
  }
}
```

## Building

```bash
./build.sh               # builds for the host architecture
ARCH=x86_64 ./build.sh
```

The build fails if the binary links against anything `provided.al2023` does not have (glibc, zlib, libssl, libcrypto). The smoke test runs the extracted layer on the Lambda `provided.al2023` image itself: an Ed25519 key built from a raw seed, `pkeyutl -rawin` sign and verify, rejection of a signature over a different message, RFC 8032 test 2 (known signature), SHA-256 and base64.

## Layer Details

- **Runtime**: `provided.al2023` only. Unlike most layers here the binary is not statically linked: it uses the runtime's OpenSSL 3 libraries. The package and the runtime libraries can differ by a patch release in either direction; OpenSSL keeps the 3.x interface stable, and both were tested (command 3.5.5 and 3.5.8 on runtime library 3.5.7).
- **Architecture**: `arm64` and `x86_64`
- **Binary location**: `/opt/bin/openssl`
- **Version**: the Amazon Linux 2023 `openssl` package at build time, recorded in `/opt/share/licenses/openssl/VERSION`
- **Size**: about 400 KB zipped, 1.1 MB unpacked
- **Dependencies**: glibc, zlib, libssl.so.3, libcrypto.so.3 (all in `provided.al2023`)
- **License**: Apache-2.0, included at `/opt/share/licenses/openssl/LICENSE.txt`

---

*Part of the [lambda-shell-layers](https://github.com/ql4b/lambda-shell-layers) collection.*

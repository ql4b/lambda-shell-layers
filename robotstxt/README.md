# robotstxt Layer

> Google's robots.txt parser and matcher for Lambda shell functions

Lambda layer with the command-line tool from [google/robotstxt](https://github.com/google/robotstxt), the parser Google uses for Googlebot and the reference behaviour behind [RFC 9309](https://www.rfc-editor.org/rfc/rfc9309) (Robots Exclusion Protocol). Use it when a shell function crawls third-party sites and has to honour their robots.txt the way site owners expect.

## Usage

```bash
robotstxt <robots.txt file> <user-agent> <url>
```

Exit status: `0` allowed, `1` disallowed, `2` usage or file error. It also prints one line, for example:

```
user-agent 'cloudless-atlas' with URI 'https://example.com/private': DISALLOWED
```

```bash
#!/bin/bash
# The tool only matches; fetching robots.txt, and what to do when the fetch
# fails, is the caller's job (RFC 9309: 4xx = no rules, 5xx or unreachable =
# disallow all).

allowed() { # robots-file url
  robotstxt "$1" my-crawler "$2" >/dev/null
}

curl -sS -A "my-crawler/1.0" -o /tmp/robots.txt https://example.com/robots.txt
if allowed /tmp/robots.txt https://example.com/some/page; then
  curl -sS -A "my-crawler/1.0" https://example.com/some/page
fi
```

The user-agent argument is matched as a product token, case-insensitively: `my-crawler` matches a `User-agent: my-crawler` group, not a `User-agent: my` group. A group for `*` applies when no group names the crawler.

### With Terraform

```hcl
module "robotstxt" {
  source     = "git::https://github.com/ql4b/terraform-aws-lambda-layer.git?ref=v1.2.0"
  name       = "robotstxt"
  source_url = "https://github.com/ql4b/lambda-shell-layers/releases/download/<version>/robotstxt-arm64-layer.zip"
}

resource "aws_lambda_function" "handler" {
  layers = [module.robotstxt.layer_arn]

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

The build pins upstream to a commit (`ROBOTSTXT_REF` in the Dockerfile) and runs a smoke test against the extracted layer on Amazon Linux 2023, including cases a naive matcher gets wrong (a misspelled `Disalow`, a byte-order mark).

## Layer Details

- **Runtime**: `provided.al2023`
- **Architecture**: `arm64` and `x86_64`
- **Binary location**: `/opt/bin/robotstxt` (upstream calls it `robots`)
- **Version**: google/robotstxt `v1.0.0-19-g22b355f` (2026-04-01)
- **Size**: about 330 KB zipped, 1.1 MB unpacked (arm64; the C++ runtime is linked in)
- **Dependencies**: glibc only (library and abseil linked statically, C++ runtime linked statically)
- **License**: Apache-2.0, included at `/opt/share/licenses/robotstxt/LICENSE`

---

*Part of the [lambda-shell-layers](https://github.com/ql4b/lambda-shell-layers) collection.*

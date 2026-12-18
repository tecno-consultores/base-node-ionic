# sinfallas/base-node-ionic

[![Docker Pulls](https://img.shields.io/docker/pulls/sinfallas/base-node-ionic?style=flat&logo=docker&color=blue)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![Image Size](https://img.shields.io/docker/image-size/sinfallas/base-node-ionic/latest?style=flat&logo=docker)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![Multi-Arch](https://img.shields.io/badge/Arch-linux%2Famd64%20%7C%20linux%2Farm64-informational)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![License: GPL-2.0-only](https://img.shields.io/badge/License-GPL--2.0--only-blue.svg)](https://github.com/tecno-consultores/base-node-ionic/blob/main/LICENSE)
[![QA-11X Rule Zero](https://img.shields.io/badge/QA--11X-Non--Root%20%7C%20Offline--Ready-0db7ed)](https://github.com/tecno-consultores/qa-11x)

## 1. Purpose and Technical Summary

`sinfallas/base-node-ionic` is a multi-architecture (`linux/amd64`, `linux/arm64`), non-root (`10001:10001`) Node.js QA-11X v2 Docker image featuring `pnpm`, Ionic CLI, `npm-shield.sh` (removing bundled `npm`/`npx` to eliminate embedded CVEs and enforcing `pnpm`), and pre-baked QA-11X v2 tools (`promptfoo`, `@finos/calm-cli`, `@pact-foundation/pact`). For browser E2E/a11y testing (`@axe-core/playwright`) use `mcr.microsoft.com/playwright`, and for mobile E2E testing with Appium 4, Android SDK, and WebdriverIO use [`sinfallas/base-mobile-appium`](https://hub.docker.com/r/sinfallas/base-mobile-appium). It supports arbitrary host UID overrides (`-u "$(id -u):$(id -g)"`) and air-gapped execution (`--network none --read-only --tmpfs /tmp:rw,exec,nosuid,nodev`).

## 2. Supported Tags and Architectures

| Tag | Node.js / Base OS | Architectures | Notes / Channel |
| :--- | :--- | :--- | :--- |
| `latest`, `26` | Node.js `26` (`slim`) | `linux/amd64`, `linux/arm64` | Current QA-11X default |
| `24` | Node.js `24` (`slim`) | `linux/amd64`, `linux/arm64` | Active LTS branch |
| `22` | Node.js `22` (`slim`) | `linux/amd64`, `linux/arm64` | Maintenance LTS branch |

## 3. Preinstalled Toolchain and Global Packages

* **Runtime & Package Manager:** `node`, `pnpm` (`minimum-release-age=1440`), `@ionic/cli`, with bundled `npm`/`npx` removed and `npm-shield.sh` guarding `/usr/local/bin/npm`.
* **QA-11X v2 Global Tools (`/opt/qa11x/node_modules`):** `promptfoo` (`pf`), `@finos/calm-cli` (`calm`), `@pact-foundation/pact`, `@pact-foundation/pact-cli`, `markdownlint-cli2`, `prettier`, `@cyclonedx/cyclonedx-npm` (`cyclonedx-npm`), `eslint`, `vue-tsc`, `typescript` (`tsc`). *(Browser `@axe-core/playwright` QA runs in `mcr.microsoft.com/playwright`; mobile Appium QA runs in [`sinfallas/base-mobile-appium`](https://hub.docker.com/r/sinfallas/base-mobile-appium)).*
* **System Utilities:** `ca-certificates`, `tzdata`, `s3fs`, `awscli`, `wget`, `nano`, `curl`, `git`.

## 4. Environment Variables, Permissions, and HEALTHCHECK

| Setting | Default Value | Description |
| :--- | :--- | :--- |
| `USER` | `10001:10001` (`appuser`) | Non-root execution; compatible with `-u "$(id -u):$(id -g)"` |
| `HOME` | `/tmp` | Writable home under `--read-only` root filesystem |
| `PNPM_HOME` | `/pnpm` | Pre-configured global `pnpm` home |
| `QA11X_GLOBAL_DIR` / `NODE_PATH` | `/opt/qa11x` / `/opt/qa11x/node_modules:...` | Air-gapped access to preinstalled QA-11X v2 packages |
| `PROMPTFOO_DISABLE_TELEMETRY` / `DO_NOT_TRACK` | `1` / `1` | Telemetry disabled by default |
| `HEALTHCHECK` | `node`, `pnpm`, `ionic`, `prettier`, `eslint`, `vue-tsc`, `markdownlint-cli2`, `cyclonedx-npm` | Interval `30s`, timeout `10s`, retries `3` |

## 5. Quickstart (`docker run` and `docker-compose.yml`)

### Offline Air-Gapped Validation (`--network none --read-only`)

```bash
docker run --rm --restart=no --network none --read-only \
  --tmpfs /tmp:rw,exec,nosuid,nodev \
  -u "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -v "$(pwd):/app:ro" \
  -w /app \
  sinfallas/base-node-ionic:26 \
  bash -euo pipefail -c '
    calm --version
    promptfoo --version
    pnpm --offline run test:unit
  '
```

### Minimal `docker-compose.yml` Service

```yaml
services:
  node-qa:
    image: sinfallas/base-node-ionic:26
    restart: "no"
    read_only: true
    cap_drop:
      - ALL
    security_opt:
      - no-new-privileges:true
    tmpfs:
      - /tmp:rw,exec,nosuid,nodev
    environment:
      HOME: /tmp
      TZ: ${TZ:-UTC}
    volumes:
      - .:/app:ro
    working_dir: /app
```

## 6. Local Build, Validation (`example/`), and Trivy Audit

All supported Node.js versions (`22`, `24`, `26` + `latest`) are built via `docker-bake.hcl` (`validate` + `release`) and verified against the embedded Vue 3 + Ionic `example/` project plus offline QA-11X v2 tool checks and pinned Trivy scanning:

```bash
# Preview resolved Bake plan and audit Dockerfile IaC
./build.sh --print
./build.sh --check

# Build locally, validate QA-11X v2 tools + npm-shield + Vue/Ionic example/ + Trivy, tag locally
./build.sh --local
./build.sh --local 26

# Validate without overwriting local tags
./build.sh --validate-only 26

# Verify linux/arm64 build and offline tool execution
./build.sh --arm64-check

# Run pinned Trivy vulnerability scan directly
docker run --rm --restart=no \
  -v /var/run/docker.sock:/var/run/docker.sock:ro \
  -v qa11x_trivy_cache:/root/.cache/trivy \
  aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb \
  image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 sinfallas/base-node-ionic:26
```

## 7. Source Code, Support, Author, and License

* **GitHub Repository:** [https://github.com/tecno-consultores/base-node-ionic](https://github.com/tecno-consultores/base-node-ionic)
* **Docker Hub:** [https://hub.docker.com/r/sinfallas/base-node-ionic](https://hub.docker.com/r/sinfallas/base-node-ionic)
* **QA-11X Blueprints:** [https://github.com/tecno-consultores/qa-11x](https://github.com/tecno-consultores/qa-11x)
* **Author:** Copyright (C) 2026 Jesus Palencia `<sinfallas@gmail.com>` (Creado en Tecno Consultores)
* **License:** [GNU General Public License v2.0 only (GPL-2.0-only)](https://github.com/tecno-consultores/base-node-ionic/blob/main/LICENSE)

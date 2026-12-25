# sinfallas/base-node-ionic

[![Docker Pulls](https://img.shields.io/docker/pulls/sinfallas/base-node-ionic?style=flat&logo=docker&color=blue)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![Multi-Arch](https://img.shields.io/badge/Arch-linux%2Famd64%20%7C%20linux%2Farm64-informational)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![Non-Root](https://img.shields.io/badge/User-10001%3A10001%20non--root-brightgreen)](https://hub.docker.com/r/sinfallas/base-node-ionic)
[![License: GPL-2.0-only](https://img.shields.io/badge/License-GPL--2.0--only-blue.svg)](https://github.com/tecno-consultores/base-node-ionic/blob/main/LICENSE)
[![Docs](https://img.shields.io/badge/Docs-EN%20%7C%20ES-0db7ed)](https://docs-11x.tecnoconsultores.net/qa-11x/docker-images/)

A ready-to-use, non-root, multi-architecture **Node.js + `pnpm` + Ionic** container image preloaded with **TypeScript (`tsc`)**, **`vue-tsc`**, **`eslint`**, **`prettier`**, **`markdownlint-cli2`**, **`cyclonedx-npm`**, **`promptfoo`**, **`@finos/calm-cli`**, and **`@pact-foundation/pact`** — so you can build, lint, typecheck, and test JavaScript/TypeScript/Ionic apps without installing Node.js on your host.

**Works 100% standalone** in any local project or CI/CD pipeline. It is also used as an official execution image by the [QA-11X](https://docs-11x.tecnoconsultores.net/qa-11x/) ecosystem, though **no QA-11X setup is required**.

> **Note on `pnpm`:** Bundled `npm`/`npx` binaries are intentionally removed to eliminate their embedded dependency CVEs; `npm-shield.sh` guides calls to `pnpm`. Use `pnpm` / `pnpm exec` for all package operations.

---

## Quick Start (Standalone Usage)

### 1. Install dependencies and run tests with `pnpm`

```bash
docker run --rm \
  -u "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -v "$(pwd):/app" \
  -w /app \
  sinfallas/base-node-ionic:latest \
  bash -euo pipefail -c "pnpm install --frozen-lockfile && pnpm run test"
```

### 2. Optional: Air-gapped offline lint, typecheck & tests (`--network none --read-only`)

```bash
docker run --rm --restart=no --network none --read-only \
  --cap-drop=ALL --security-opt=no-new-privileges:true \
  --tmpfs /tmp:rw,exec,nosuid,nodev \
  -u "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -v "$(pwd):/app:ro" \
  -w /app \
  sinfallas/base-node-ionic:26 \
  bash -euo pipefail -c "eslint . && prettier --check . && pnpm --offline run test:unit"
```

---

## Supported Tags & Architectures

| Tag | Node.js / Base OS | Architectures | Channel |
| :--- | :--- | :--- | :--- |
| `latest`, `26` | Node.js `26` (`slim`) | `linux/amd64`, `linux/arm64` | Current default |
| `24` | Node.js `24` (`slim`) | `linux/amd64`, `linux/arm64` | Active LTS branch |
| `22` | Node.js `22` (`slim`) | `linux/amd64`, `linux/arm64` | Maintenance LTS branch |

---

## What's Included

- **Runtime & Package Manager:** `node`, `pnpm` (`minimum-release-age=1440`), `@ionic/cli`, `npm-shield.sh`.
- **Code Quality & Typing (`/opt/qa11x/node_modules`):** `typescript` (`tsc`), `vue-tsc`, `eslint`, `prettier`, `markdownlint-cli2`.
- **Contracts, Architecture, LLM & SBOM:** `promptfoo` (`pf`), `@finos/calm-cli` (`calm`), `@pact-foundation/pact`, `@pact-foundation/pact-cli`, `@cyclonedx/cyclonedx-npm` (`cyclonedx-npm`).
- **Utilities:** `git`, `curl`, `wget`, `awscli`, `s3fs`, `nano`, `ca-certificates`, `tzdata`.
- **Container Defaults:** `USER 10001:10001` (`appuser`), `WORKDIR /app`, `HOME=/tmp`, `PNPM_HOME=/pnpm`, `NODE_PATH` pre-wired to `/opt/qa11x/node_modules`, telemetry disabled (`DO_NOT_TRACK=1`, `PROMPTFOO_DISABLE_TELEMETRY=1`).

> Looking for mobile E2E testing with Appium 4 + Android SDK? Use [`sinfallas/base-mobile-appium`](https://hub.docker.com/r/sinfallas/base-mobile-appium).

---

## Documentation, Source & Support

- **Full Standalone Guide, CI/CD & Compose Recipes:** [English](https://docs-11x.tecnoconsultores.net/qa-11x/docker-images/) · [Español](https://docs-11x.tecnoconsultores.net/es/qa-11x/docker-images/)
- **Docker Troubleshooting (UID/GID, caches & read-only tips):** [docs-11x.tecnoconsultores.net/qa-11x/docker-troubleshooting/](https://docs-11x.tecnoconsultores.net/qa-11x/docker-troubleshooting/)
- **Source Code, Dockerfile & Local Build Guide:** [github.com/tecno-consultores/base-node-ionic](https://github.com/tecno-consultores/base-node-ionic)
- **License:** [GPL-2.0-only](https://github.com/tecno-consultores/base-node-ionic/blob/main/LICENSE) — Copyright (C) 2026 Jesus Palencia (Tecno Consultores)

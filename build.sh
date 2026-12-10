#!/usr/bin/env bash
# Made by Sinfallas <sinfallas@gmail.com>
# Licence: GPL-2.0-only

set -euo pipefail

if [[ "$EUID" -eq 0 ]]; then
  printf '\033[0;31mERROR: NO debe ejecutarse como root.\033[0m\n' >&2
  exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

readonly IMAGE_NAME="sinfallas/base-node-ionic"
readonly BUILDER_NAME="${BUILDER_NAME:-base-node-ionic-builder}"
readonly PLATFORMS="${PLATFORMS:-linux/arm64,linux/amd64}"
readonly DEFAULT_VERSIONS=(22 24 26)
readonly LATEST_VERSION="${LATEST_NODE_VERSION:-26}"
readonly CACHE_MAX_AGE="168h"
readonly BAKE_FILE="${SCRIPT_DIR}/docker-bake.hcl"
readonly TRIVY_IMAGE="aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb"
readonly TRIVY_DB_REPOS="public.ecr.aws/aquasecurity/trivy-db:2,ghcr.io/aquasecurity/trivy-db:2,mirror.gcr.io/aquasec/trivy-db:2"
readonly TRIVY_JAVA_DB_REPOS="public.ecr.aws/aquasecurity/trivy-java-db:1,ghcr.io/aquasecurity/trivy-java-db:1,mirror.gcr.io/aquasec/trivy-java-db:1"

LOCAL_ONLY=0
VALIDATE_ONLY=0
ARM64_CHECK=0
PRINT_ONLY=0
CHECK_ONLY=0
BAKE_JOBS="${BAKE_JOBS:-3}"
SELECTED_VERSIONS=()

usage() {
  cat <<EOF
Uso: ${BASH_SOURCE[0]} [opciones] [versiones...]

Opciones:
  --local          Compila en plataforma local, valida example/ + herramientas QA-11X v2 + Trivy y etiqueta localmente sin publicar.
  --validate-only  Compila y valida example/ + herramientas QA-11X v2 + Trivy sin etiquetar ni publicar.
  --arm64-check    Compila y valida linux/arm64 (Node ${LATEST_VERSION}) sin publicar.
  --print          Muestra el plan resuelto de docker-bake.hcl y sale.
  --check          Ejecuta docker buildx bake --check y trivy config sobre Dockerfile.
  -j, --jobs N     Concurrencia máxima de Bake (por defecto: ${BAKE_JOBS}).
  -h, --help       Muestra esta ayuda.

Versiones soportadas (opcional, por defecto todas): ${DEFAULT_VERSIONS[*]}
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --local)
      LOCAL_ONLY=1
      shift
      ;;
    --validate-only)
      VALIDATE_ONLY=1
      shift
      ;;
    --arm64-check)
      ARM64_CHECK=1
      shift
      ;;
    --print)
      PRINT_ONLY=1
      shift
      ;;
    --check)
      CHECK_ONLY=1
      shift
      ;;
    -j | --jobs)
      if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
        printf '\033[0;31mERROR: --jobs requiere un entero positivo.\033[0m\n' >&2
        exit 1
      fi
      BAKE_JOBS="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    22 | 24 | 26)
      SELECTED_VERSIONS+=("$1")
      shift
      ;;
    node-22 | node-24 | node-26)
      SELECTED_VERSIONS+=("${1#node-}")
      shift
      ;;
    *)
      printf '\033[0;31mERROR: Opción o versión desconocida: %s\033[0m\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "${#SELECTED_VERSIONS[@]}" -eq 0 ]]; then
  SELECTED_VERSIONS=("${DEFAULT_VERSIONS[@]}")
fi

NODE_VERSIONS_CSV="$(IFS=,; printf '%s' "${SELECTED_VERSIONS[*]}")"
readonly LOCAL_ONLY VALIDATE_ONLY ARM64_CHECK PRINT_ONLY CHECK_ONLY BAKE_JOBS NODE_VERSIONS_CSV

case "$(uname -m)" in
  x86_64 | amd64) HOST_PLATFORM="linux/amd64" ;;
  aarch64 | arm64) HOST_PLATFORM="linux/arm64" ;;
  *)
    printf '\033[0;31mERROR: Arquitectura de host no soportada: %s.\033[0m\n' "$(uname -m)" >&2
    exit 1
    ;;
esac
readonly HOST_PLATFORM

CREATED_BUILDER=0
limpiar_imagenes_temporales() {
  local version
  for version in "${SELECTED_VERSIONS[@]}"; do
    docker image rm -f "${IMAGE_NAME}:validate-${version}" >/dev/null 2>&1 || true
  done
  docker image rm -f "${IMAGE_NAME}:validate-arm64-${LATEST_VERSION}" >/dev/null 2>&1 || true
  if [[ "$CREATED_BUILDER" -eq 1 ]]; then
    docker buildx rm -f "$BUILDER_NAME" >/dev/null 2>&1 || true
    CREATED_BUILDER=0
  fi
}
trap limpiar_imagenes_temporales EXIT

if ! docker info >/dev/null 2>&1 || ! docker buildx version >/dev/null 2>&1; then
  printf '\033[0;31mERROR: Docker o docker buildx no están disponibles.\033[0m\n' >&2
  exit 1
fi

if [[ ! -f "${SCRIPT_DIR}/Dockerfile" || ! -f "$BAKE_FILE" || ! -f "${SCRIPT_DIR}/example/package.json" ]]; then
  printf '\033[0;31mERROR: Faltan Dockerfile, docker-bake.hcl o example/package.json en %s.\033[0m\n' "$SCRIPT_DIR" >&2
  exit 1
fi

CURRENT_DATE="${BUILD_DATE:-$(date -u +'%Y-%m-%dT%H:%M:%SZ')}"
readonly CURRENT_DATE

auditar_trivy_config() {
  printf '\033[1;33m==> Auditando Dockerfile con Trivy config...\033[0m\n'
  docker run --rm --restart=no --network none \
    -v "${SCRIPT_DIR}:/src:ro" \
    "$TRIVY_IMAGE" config \
    --skip-check-update \
    --file-patterns 'dockerfile:^Dockerfile.*$' \
    --severity HIGH,CRITICAL \
    --exit-code 1 \
    /src
}

if [[ "$PRINT_ONLY" -eq 1 ]]; then
  env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
    PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
    docker buildx bake --file "$BAKE_FILE" --print validate validate-arm64 release
  exit 0
fi

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
    PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
    docker buildx bake --file "$BAKE_FILE" --check validate release
  auditar_trivy_config
  exit 0
fi

asegurar_builder() {
  local platforms_info
  if ! docker buildx inspect "$BUILDER_NAME" >/dev/null 2>&1; then
    docker buildx create --name "$BUILDER_NAME" --driver docker-container --bootstrap >/dev/null
    CREATED_BUILDER=1
  fi
  platforms_info="$(docker buildx inspect --bootstrap "$BUILDER_NAME")"
  if [[ "$platforms_info" != *"linux/arm64"* || "$platforms_info" != *"linux/amd64"* ]]; then
    docker run --privileged --rm tonistiigi/binfmt --install all
    docker buildx inspect --bootstrap "$BUILDER_NAME" >/dev/null
  fi
}

validar_imagen() {
  local version="$1"
  local test_tag="$2"
  local expected_arch="${3:-}"
  local host_uid host_gid description source_label
  host_uid="$(id -u)"
  host_gid="$(id -g)"

  printf '\033[1;33m==> Validando %s (Node %s, herramientas QA-11X v2 offline + example/ Vue 3 + Ionic)...\033[0m\n' "$test_tag" "$version"
  description="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.description"}}' "$test_tag")"
  if [[ "$description" != *"Node.js ${version} "* ]]; then
    printf '\033[0;31mERROR: Label OCI inesperado para Node %s: %s\033[0m\n' "$version" "$description" >&2
    exit 1
  fi
  source_label="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.source"}}' "$test_tag")"
  if [[ "$source_label" != "https://github.com/tecno-consultores/base-node-ionic" ]]; then
    printf '\033[0;31mERROR: Label oci.source inesperado: %s\033[0m\n' "$source_label" >&2
    exit 1
  fi

  # 1. Prueba 100% air-gapped --network none --read-only (herramientas QA-11X v2 + negativos)
  docker run --rm --restart=no --network none --read-only \
    --tmpfs /tmp:rw,exec,nosuid,nodev \
    -e HOME=/tmp \
    -e "EXPECTED_NODE_MAJOR=${version}" \
    -e "EXPECTED_ARCH=${expected_arch}" \
    "$test_tag" bash -euo pipefail -c '
      [[ "$(id -u)" -eq 10001 ]]
      if [[ -n "${EXPECTED_ARCH}" ]]; then
        [[ "$(uname -m)" == "${EXPECTED_ARCH}" ]]
      fi
      node_ver="$(node --version)"
      [[ "$node_ver" == "v${EXPECTED_NODE_MAJOR}."* ]]
      pnpm --version >/dev/null
      ionic --version >/dev/null
      git --version >/dev/null
      curl --version >/dev/null
      aws --version >/dev/null
      promptfoo --version >/dev/null
      calm --version >/dev/null
      appium --version >/dev/null
      markdownlint-cli2 --version >/dev/null
      prettier --version >/dev/null
      cyclonedx-npm --version >/dev/null
      eslint --version >/dev/null
      vue-tsc --version >/dev/null
      tsc --version >/dev/null
      mkdir -p /tmp/lint-smoke
      cd /tmp/lint-smoke
      printf "# Valid Title\n\nValid paragraph.\n" > ok.md
      printf "#BadHeading\n\n### Skipped level\n" > bad.md
      markdownlint-cli2 ok.md >/dev/null
      if markdownlint-cli2 bad.md >/dev/null 2>&1; then
        printf "ERROR: markdownlint-cli2 no falló con bad.md\n" >&2
        exit 1
      fi
      printf "const ok = 1;\n" > ok.js
      printf "const   bad=1" > bad.js
      prettier --check ok.js >/dev/null
      if prettier --check bad.js >/dev/null 2>&1; then
        printf "ERROR: prettier no falló con bad.js\n" >&2
        exit 1
      fi
      printf "export default [{ rules: { \"no-unused-vars\": \"error\" } }];\n" > eslint.config.mjs
      printf "export const clean = 1;\n" > clean.mjs
      printf "const unusedVar = 1;\n" > unused.mjs
      eslint clean.mjs >/dev/null
      if eslint unused.mjs >/dev/null 2>&1; then
        printf "ERROR: eslint no falló con unused.mjs\n" >&2
        exit 1
      fi
      printf "{\"compilerOptions\":{\"strict\":true,\"noEmit\":true}}\n" > tsconfig.json
      printf "export const sum = (a: number, b: number): number => a + b;\n" > good.ts
      vue-tsc --noEmit -p tsconfig.json
      printf "export const broken: number = \"not-a-number\";\n" > bad.ts
      if vue-tsc --noEmit -p tsconfig.json >/dev/null 2>&1; then
        printf "ERROR: vue-tsc no falló con bad.ts\n" >&2
        exit 1
      fi
      [[ -d /opt/qa11x/node_modules/@axe-core/playwright ]]
      [[ -d /opt/qa11x/node_modules/@pact-foundation/pact ]]
      [[ ! -d /usr/local/lib/node_modules/npm ]]
      [[ ! -e /usr/local/bin/.npm-real ]]
      [[ ! -e /usr/local/bin/npx ]]
      if npm install >/dev/null 2>&1; then
        printf "ERROR: npm-shield no bloqueó npm install\n" >&2
        exit 1
      fi
      if npm ci >/dev/null 2>&1; then
        printf "ERROR: npm-shield no bloqueó npm ci\n" >&2
        exit 1
      fi
      if npm --version >/dev/null 2>&1; then
        printf "ERROR: npm-shield no bloqueó npm --version\n" >&2
        exit 1
      fi
    '

  # 2. Compilación real de example/ (Vue 3 + Ionic con pnpm --frozen-lockfile)
  if [[ -z "$expected_arch" || "$expected_arch" == "$(uname -m)" ]]; then
    docker run --rm --restart=no \
      -u "${host_uid}:${host_gid}" \
      -e HOME=/tmp \
      -e pnpm_config_store_dir=/tmp/pnpm-store \
      -v "${SCRIPT_DIR}/example:/src:ro" \
      "$test_tag" bash -euo pipefail -c '
        cp -a /src/. /tmp/app/
        cd /tmp/app
        CI=true pnpm install --frozen-lockfile
        CI=true ionic build --no-interactive
        [[ -s /tmp/app/dist/index.html ]]
      '
  fi

  printf '\033[1;33m==> Auditando %s con Trivy image (HIGH/CRITICAL = 0)...\033[0m\n' "$test_tag"
  docker run --rm --restart=no \
    -v /var/run/docker.sock:/var/run/docker.sock:ro \
    -v qa11x_trivy_cache:/root/.cache/trivy \
    "$TRIVY_IMAGE" image \
    --db-repository "$TRIVY_DB_REPOS" \
    --java-db-repository "$TRIVY_JAVA_DB_REPOS" \
    --severity HIGH,CRITICAL \
    --ignore-unfixed \
    --exit-code 1 \
    "$test_tag"
}

limpiar_cache_antigua() {
  printf '\033[1;34m==> Purgando caché de BuildKit e imágenes huérfanas con antigüedad > %s...\033[0m\n' "$CACHE_MAX_AGE"
  docker buildx prune --builder "$BUILDER_NAME" -af --filter "until=${CACHE_MAX_AGE}" >/dev/null || true
  docker image prune -f --filter "until=${CACHE_MAX_AGE}" >/dev/null || true
}

asegurar_builder
auditar_trivy_config

if [[ "$ARM64_CHECK" -eq 1 ]]; then
  printf '\033[1;34m==> [ARM64] Compilando y validando Node %s (linux/arm64)...\033[0m\n' "$LATEST_VERSION"
  env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
    PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
    docker buildx bake --builder "$BUILDER_NAME" --file "$BAKE_FILE" --jobs "$BAKE_JOBS" validate-arm64
  validar_imagen "$LATEST_VERSION" "${IMAGE_NAME}:validate-arm64-${LATEST_VERSION}" "aarch64"
  printf '\033[1;32m✔ Validación linux/arm64 completada con éxito.\033[0m\n'
  exit 0
fi

printf '\033[1;34m==> [1/3] Compilando Node %s en paralelo (%s, jobs=%s) con docker buildx bake...\033[0m\n' "${SELECTED_VERSIONS[*]}" "$HOST_PLATFORM" "$BAKE_JOBS"
env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
  PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
  docker buildx bake --builder "$BUILDER_NAME" --file "$BAKE_FILE" --jobs "$BAKE_JOBS" validate

printf '\033[1;34m==> [2/3] Ejecutando pruebas con example/ sobre Node %s...\033[0m\n' "${SELECTED_VERSIONS[*]}"
for version in "${SELECTED_VERSIONS[@]}"; do
  validar_imagen "$version" "${IMAGE_NAME}:validate-${version}"
done

if [[ "$LOCAL_ONLY" -eq 1 ]]; then
  for version in "${SELECTED_VERSIONS[@]}"; do
    docker tag "${IMAGE_NAME}:validate-${version}" "${IMAGE_NAME}:${version}"
    if [[ "$version" == "$LATEST_VERSION" ]]; then
      docker tag "${IMAGE_NAME}:validate-${version}" "${IMAGE_NAME}:latest"
    fi
  done
  printf '\033[1;32m✔ Imágenes locales certificadas y etiquetadas (%s).\033[0m\n' "${SELECTED_VERSIONS[*]}"
  exit 0
fi

if [[ "$VALIDATE_ONLY" -eq 1 ]]; then
  printf '\033[1;32m✔ Validación local completada (--validate-only).\033[0m\n'
  exit 0
fi

printf '\033[1;34m==> [2.5/3] Validación previa linux/arm64 (Node %s) antes de publicar...\033[0m\n' "$LATEST_VERSION"
env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
  PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
  docker buildx bake --builder "$BUILDER_NAME" --file "$BAKE_FILE" --jobs "$BAKE_JOBS" validate-arm64
validar_imagen "$LATEST_VERSION" "${IMAGE_NAME}:validate-arm64-${LATEST_VERSION}" "aarch64"

printf '\033[1;34m==> [3/3] Publicando Node %s multi-arch (%s) con docker buildx bake...\033[0m\n' "${SELECTED_VERSIONS[*]}" "$PLATFORMS"
env IMAGE_NAME="$IMAGE_NAME" BUILD_DATE="$CURRENT_DATE" HOST_PLATFORM="$HOST_PLATFORM" \
  PLATFORMS="$PLATFORMS" NODE_VERSIONS="$NODE_VERSIONS_CSV" LATEST_NODE_VERSION="$LATEST_VERSION" \
  docker buildx bake --builder "$BUILDER_NAME" --file "$BAKE_FILE" --jobs "$BAKE_JOBS" --push release

limpiar_cache_antigua
printf '\033[1;32mfinalizado...\033[0m\n'
exit 0

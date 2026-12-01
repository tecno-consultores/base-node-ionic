#!/usr/bin/env bash
# Made by Sinfallas <sinfallas@gmail.com>
# Licence: GPL-2

set -euo pipefail

if [[ "$EUID" -eq 0 ]]; then
	printf '\033[0;31mERROR: NO debe ejecutarse como root.\033[0m\n' >&2
	exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

readonly IMAGE_NAME="sinfallas/base-node-ionic"
readonly BUILDER_NAME="base-node-ionic-builder"
readonly PLATFORMS="linux/arm64,linux/amd64"
readonly NODE_VERSIONS=(22 24 26)
readonly CACHE_MAX_AGE="168h"
readonly BAKE_FILE="${SCRIPT_DIR}/docker-bake.hcl"

VALIDATE_ONLY=0
while [[ $# -gt 0 ]]; do
	case "$1" in
		--validate-only)
			VALIDATE_ONLY=1
			shift
			;;
		-h|--help)
			printf 'Uso: %s [--validate-only]\n' "${BASH_SOURCE[0]}"
			printf '  --validate-only  Compila en paralelo para la arquitectura local y ejecuta example/ sin publicar.\n'
			exit 0
			;;
		*)
			printf '\033[0;31mERROR: Opción desconocida: %s\033[0m\n' "$1" >&2
			exit 1
			;;
	esac
done
readonly VALIDATE_ONLY

case "$(uname -m)" in
	x86_64|amd64)
		HOST_PLATFORM="linux/amd64"
		;;
	aarch64|arm64)
		HOST_PLATFORM="linux/arm64"
		;;
	*)
		printf '\033[0;31mERROR: Arquitectura de host no soportada: %s.\033[0m\n' "$(uname -m)" >&2
		exit 1
		;;
esac
readonly HOST_PLATFORM

limpiar_imagenes_temporales() {
	local version
	for version in "${NODE_VERSIONS[@]}"; do
		docker image rm -f "${IMAGE_NAME}:validate-${version}" >/dev/null 2>&1 || true
	done
}

trap limpiar_imagenes_temporales EXIT

if ! docker info >/dev/null 2>&1; then
	printf '\033[0;31mERROR: El demonio de Docker no está disponible o el usuario no tiene permisos.\033[0m\n' >&2
	exit 1
fi

if ! docker buildx version >/dev/null 2>&1; then
	printf '\033[0;31mERROR: docker buildx no está instalado o no está disponible.\033[0m\n' >&2
	exit 1
fi

if [[ ! -f "${SCRIPT_DIR}/Dockerfile" || ! -f "$BAKE_FILE" ]]; then
	printf '\033[0;31mERROR: Faltan Dockerfile o docker-bake.hcl en %s.\033[0m\n' "$SCRIPT_DIR" >&2
	exit 1
fi

if [[ ! -f "${SCRIPT_DIR}/example/package.json" ]]; then
	printf '\033[0;31mERROR: No se encontró el proyecto de validación en %s/example.\033[0m\n' "$SCRIPT_DIR" >&2
	exit 1
fi

if [[ -t 1 ]]; then
	clear || true
fi

CURRENT_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
readonly CURRENT_DATE

asegurar_builder() {
	local platforms_info

	if ! docker buildx inspect "$BUILDER_NAME" >/dev/null 2>&1; then
		docker buildx create --name "$BUILDER_NAME" --driver docker-container --bootstrap >/dev/null
	fi

	platforms_info="$(docker buildx inspect --bootstrap "$BUILDER_NAME")"
	if [[ "$platforms_info" != *"linux/arm64"* || "$platforms_info" != *"linux/amd64"* ]]; then
		docker run --privileged --rm tonistiigi/binfmt --install all
		docker buildx inspect --bootstrap "$BUILDER_NAME" >/dev/null
	fi
}

validar_imagen() {
	local version="$1"
	local test_tag="${IMAGE_NAME}:validate-${version}"
	local description

	printf '\033[1;33m==> Validando %s (Node %s) compilando example/ (Vue 3 + Ionic)...\033[0m\n' "$test_tag" "$version"
	description="$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.description"}}' "$test_tag")"
	if [[ "$description" != *"Node.js ${version} "* ]]; then
		printf '\033[0;31mERROR: Label OCI inesperado para Node %s: %s\033[0m\n' "$version" "$description" >&2
		exit 1
	fi

	docker run --rm \
		-e "EXPECTED_NODE_MAJOR=${version}" \
		-v "${SCRIPT_DIR}/example:/src:ro" \
		"$test_tag" \
		bash -euo pipefail -c '
			[[ "$(id -u)" -eq 10001 ]]
			node_ver="$(node --version)"
			[[ "$node_ver" == "v${EXPECTED_NODE_MAJOR}."* ]]
			pnpm --version >/dev/null
			ionic --version >/dev/null
			git --version >/dev/null
			curl --version >/dev/null
			aws --version >/dev/null

			if npm install >/dev/null 2>&1; then
				printf "ERROR: npm-shield no bloqueó npm install\n" >&2
				exit 1
			fi

			cp -a /src/. /app/
			CI=true pnpm install --frozen-lockfile
			CI=true ionic build --no-interactive
			[[ -s /app/dist/index.html ]]
		'
}

limpiar_cache_antigua() {
	printf '\033[1;34m==> Purgando caché de BuildKit e imágenes huérfanas con antigüedad > %s...\033[0m\n' "$CACHE_MAX_AGE"
	docker buildx prune --builder "$BUILDER_NAME" -af --filter "until=${CACHE_MAX_AGE}" >/dev/null || true
	docker image prune -f --filter "until=${CACHE_MAX_AGE}" >/dev/null || true
}

asegurar_builder

printf '\033[1;34m==> [1/3] Compilando Node %s en paralelo (%s) con docker buildx bake...\033[0m\n' "${NODE_VERSIONS[*]}" "$HOST_PLATFORM"
env \
	IMAGE_NAME="$IMAGE_NAME" \
	BUILD_DATE="$CURRENT_DATE" \
	CACHE_BUST="$CURRENT_DATE" \
	HOST_PLATFORM="$HOST_PLATFORM" \
	docker buildx bake \
		--builder "$BUILDER_NAME" \
		--file "$BAKE_FILE" \
		validate

printf '\033[1;34m==> [2/3] Ejecutando pruebas con example/ sobre Node %s...\033[0m\n' "${NODE_VERSIONS[*]}"
for version in "${NODE_VERSIONS[@]}"; do
	validar_imagen "$version"
done
limpiar_imagenes_temporales

if [[ "$VALIDATE_ONLY" -eq 0 ]]; then
	printf '\033[1;34m==> [3/3] Publicando Node %s multi-arch (%s) en paralelo con docker buildx bake...\033[0m\n' "${NODE_VERSIONS[*]}" "$PLATFORMS"
	env \
		IMAGE_NAME="$IMAGE_NAME" \
		BUILD_DATE="$CURRENT_DATE" \
		CACHE_BUST="$CURRENT_DATE" \
		PLATFORMS="$PLATFORMS" \
		docker buildx bake \
			--builder "$BUILDER_NAME" \
			--file "$BAKE_FILE" \
			--push \
			release
else
	printf '\033[1;33m==> [3/3] Omitido (--validate-only activo).\033[0m\n'
fi

limpiar_cache_antigua

printf '\033[1;32mfinalizado...\033[0m\n'
exit 0

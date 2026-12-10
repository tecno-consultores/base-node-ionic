#!/usr/bin/env bash
# Made by Sinfallas <sinfallas@gmail.com>
# Licence: GPL-2.0-only

set -euo pipefail

printf '\033[1;31m[BLOQUEO ARQUITECTÓNICO] npm fue eliminado de esta imagen endurecida para evitar CVEs en sus dependencias embebidas. Usa pnpm.\033[0m\n' >&2
exit 1

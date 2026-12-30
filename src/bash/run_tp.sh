#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

PYTHON="$PROJECT_DIR/.venv/bin/python"

if [[ ! -x "$PYTHON" ]]; then
    printf 'Ambiente virtual não encontrado: %s\n' "$PYTHON" >&2
    exit 1
fi

export PGDATABASE="${PGDATABASE:-sigm_tp_dp}"
export PGUSER="${PGUSER:-postgres}"

exec "$PYTHON" "$PROJECT_DIR/src/python/main.py"

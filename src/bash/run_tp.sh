#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
PYTHON="$PROJECT_DIR/.venv/bin/python"

if [[ ! -x "$PYTHON" ]]; then
    command -v python3 >/dev/null || {
        printf 'Python 3 não encontrado.\n' >&2
        exit 1
    }
    printf 'A criar o ambiente virtual Python...\n'
    python3 -m venv "$PROJECT_DIR/.venv"
fi

# pip reutiliza as dependências já instaladas quando satisfazem requirements.txt.
"$PYTHON" -m pip --disable-pip-version-check install -r "$PROJECT_DIR/requirements.txt"

export PGDATABASE="${PGDATABASE:-sigm_tp}"
export PGUSER="${PGUSER:-postgres}"

exec "$PYTHON" "$PROJECT_DIR/src/python/main.py"

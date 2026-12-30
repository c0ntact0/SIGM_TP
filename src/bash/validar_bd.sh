#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
DB_NAME="${1:-sigm_tp_validacao}"

if [[ $# -gt 1 || ! "$DB_NAME" =~ ^sigm_tp_validacao[a-zA-Z0-9_]*$ || ${#DB_NAME} -gt 63 ]]; then
    printf 'Utilização: bash %s [sigm_tp_validacao...]\n' "$0" >&2
    exit 1
fi

for cmd in psql createdb python3; do
    command -v "$cmd" >/dev/null || { printf 'Comando em falta: %s\n' "$cmd" >&2; exit 1; }
done

# criar_bd.sh recusa bases existentes. Nunca elimina ou reutiliza uma BD.
bash "$ROOT/src/bash/criar_bd.sh" --vazio "$DB_NAME"

for file in 01_tipos.sql 02_operadores.sql 03_modelo.sql 04_integridade.sql 04_espaco.sql 04_configuracao.sql 05_cinematica.sql 05_limites.sql 06_mobilidade.sql 07_percepcao.sql 08_comportamentos.sql 09_fronteiras.sql 09_captura_continua.sql 10_simulacao.sql 10_evolucao.sql 10_gestao.sql 10_integracao.sql 11_vistas.sql 12_cenarios.sql 13_participantes.sql 05_validacao_global.sql; do
    printf '\n=== %s ===\n' "$file"
    psql -X -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$ROOT/tests/sql/$file"
done

python3 "$ROOT/tests/python/05_concorrencia.py" "$DB_NAME"
printf '\nValidação global: OK\nBase de dados de teste conservada: %s\n' "$DB_NAME"

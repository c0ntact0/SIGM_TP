#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SQL_DIR="$SCRIPT_DIR/../sql"
# --vazio é reservado à validação do modelo sem dados de demonstração.
SEED=1
if [[ "${1:-}" == "--vazio" ]]; then
    SEED=0
    shift
fi
DB_NAME="${1:-sigm_tp}"
export PGUSER="${PGUSER:-postgres}"

if [[ $# -gt 1 || ! "$DB_NAME" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ || ${#DB_NAME} -gt 63 ]]; then
    printf 'Utilização: bash %s [--vazio] [nome_bd]\n' "$0" >&2
    exit 1
fi

for cmd in createdb psql; do
    command -v "$cmd" >/dev/null || {
        printf 'Comando não encontrado: %s\n' "$cmd" >&2
        exit 1
    }
done

for file in 00_extensoes.sql 01_tipos.sql 02_operadores.sql 03_modelo.sql 04_integridade.sql 04_espaco.sql 04_configuracao.sql 05_cinematica.sql 05_limites.sql 06_mobilidade.sql 07_percepcao.sql 08_comportamentos.sql 09_fronteiras.sql 09_captura_continua.sql 10_simulacao.sql 10_evolucao.sql 10_gestao.sql 11_vistas.sql; do
    [[ -r "$SQL_DIR/$file" ]] || {
        printf 'Ficheiro SQL não encontrado: %s\n' "$SQL_DIR/$file" >&2
        exit 1
    }
done

SEED_ARGS=()
if [[ "$SEED" == 1 ]]; then
    [[ -r "$SQL_DIR/12_ambiente_default.sql" && -r "$SCRIPT_DIR/../../cenarios/05_objetivo4.sql" ]] || {
        printf 'Ficheiro de ambiente predefinido em falta.\n' >&2
        exit 1
    }
    SEED_ARGS=(--file="$SQL_DIR/12_ambiente_default.sql")
fi

# Não elimina nem reutiliza uma base de dados existente.
createdb --maintenance-db=postgres --template=template0 -- "$DB_NAME"

if ! psql -X --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
    --single-transaction \
    --file="$SQL_DIR/00_extensoes.sql" \
    --file="$SQL_DIR/01_tipos.sql" \
    --file="$SQL_DIR/02_operadores.sql" \
    --file="$SQL_DIR/03_modelo.sql" \
    --file="$SQL_DIR/04_integridade.sql" \
    --file="$SQL_DIR/04_espaco.sql" \
    --file="$SQL_DIR/04_configuracao.sql" \
    --file="$SQL_DIR/05_cinematica.sql" \
    --file="$SQL_DIR/05_limites.sql" \
    --file="$SQL_DIR/06_mobilidade.sql" \
    --file="$SQL_DIR/07_percepcao.sql" \
    --file="$SQL_DIR/08_comportamentos.sql" \
    --file="$SQL_DIR/09_fronteiras.sql" \
    --file="$SQL_DIR/09_captura_continua.sql" \
    --file="$SQL_DIR/10_simulacao.sql" \
    --file="$SQL_DIR/10_evolucao.sql" \
    --file="$SQL_DIR/10_gestao.sql" \
    --file="$SQL_DIR/11_vistas.sql" ${SEED_ARGS[@]+"${SEED_ARGS[@]}"}; then
    printf 'Inicialização falhou. A base de dados %s foi conservada para diagnóstico.\n' "$DB_NAME" >&2
    exit 1
fi

printf 'Base de dados %s inicializada com sucesso.\n' "$DB_NAME"

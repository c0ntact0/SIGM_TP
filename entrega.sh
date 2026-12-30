#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
OUTPUT="$ROOT/SIGM_14_ft.zip"

command -v zip >/dev/null || { printf 'Comando zip não encontrado.\n' >&2; exit 1; }
command -v unzip >/dev/null || { printf 'Comando unzip não encontrado.\n' >&2; exit 1; }

# Lista positiva: não incluir testes, validação, ambiente virtual, Git,
# ficheiros de cache, backups, dumps ou entregas anteriores.
FILES=(
    README.md requirements.txt prompt_set.txt entrega.sh
    src/bash/criar_bd.sh src/bash/run_tp.sh
    src/python/*.py src/sql/*.sql
    src/sql/migrations/*.sql
    cenarios/*.sql cenarios/README.md
    qgis/SIGM_TP.qgz qgis/styles/*.qml
    relatorio/relatorio.md relatorio/relatorio.pdf relatorio/images/*.svg
    docs/index.html
)

for file in "${FILES[@]}"; do
    [[ -f "$file" ]] || { printf 'Ficheiro em falta: %s\n' "$file" >&2; exit 1; }
done

if [[ relatorio/relatorio.md -nt relatorio/relatorio.pdf ]]; then
    printf 'O relatório Markdown é mais recente que o PDF. Regenera o PDF antes da entrega.\n' >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "$ROOT/.entrega.XXXXXXXX")"
trap 'rm -rf -- "$TMP_DIR"' EXIT
zip -q "$TMP_DIR/SIGM_14_ft.zip" "${FILES[@]}"
unzip -tq "$TMP_DIR/SIGM_14_ft.zip"
mv -f -- "$TMP_DIR/SIGM_14_ft.zip" "$OUTPUT"
printf 'Entrega criada: %s\n' "$OUTPUT"
unzip -Z1 "$OUTPUT"

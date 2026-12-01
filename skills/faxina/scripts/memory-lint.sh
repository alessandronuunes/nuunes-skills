#!/usr/bin/env bash

# Checagens mecânicas da memória persistente de um projeto do Claude Code.
# Imprime uma linha por problema; silencioso quando está tudo certo.
# Julgamento (PR mergeada, duplicata, estado de repo disfarçado) fica com o agente faxina-memoria.
#
# Uso:
#   memory-lint.sh [pasta-da-memoria]     # padrão: a pasta do projeto do cwd
#   exit 0 sempre; o chamador lê a saída.

set -uo pipefail

LIMIT=60
DIR="${1:-$HOME/.claude/projects/$(pwd | sed 's|[^a-zA-Z0-9]|-|g')/memory}"

[ -d "$DIR" ] || exit 0

cd "$DIR" || exit 0

files=()
for f in *.md; do
    [ "$f" = "MEMORY.md" ] && continue
    [ -f "$f" ] && files+=("$f")
done

count=${#files[@]}
if [ "$count" -gt "$LIMIT" ]; then
    echo "contagem: $count arquivos (limite $LIMIT)"
fi

index_entries=""
if [ -f MEMORY.md ]; then
    index_entries="$(grep -oE '\]\([^)]+\.md\)' MEMORY.md | sed -E 's/^\]\((.*)\)$/\1/' || true)"
    while IFS= read -r target; do
        [ -n "$target" ] || continue
        [ -f "$target" ] || echo "índice: MEMORY.md aponta para $target, que não existe"
    done <<< "$index_entries"
fi

for f in ${files[@]+"${files[@]}"}; do
    if ! printf '%s\n' "$index_entries" | grep -qxF "$f"; then
        echo "índice: $f não está no MEMORY.md"
    fi

    slug="${f%.md}"
    name="$(sed -n '2,8p' "$f" | sed -nE 's/^name:[[:space:]]*"?([^"]+)"?[[:space:]]*$/\1/p' | head -1)"
    if [ -n "$name" ] && [ "$name" != "$slug" ] && [ "${slug#*_}" != "$name" ] && [ "${slug#*-}" != "$name" ]; then
        echo "cabeçalho: $f tem name: $name, que não bate com o nome do arquivo"
    fi

    while IFS= read -r link; do
        [ -n "$link" ] || continue
        found=0
        for candidate in "$link.md" *_"$link".md *-"$link".md; do
            [ -f "$candidate" ] && found=1
        done
        [ "$found" = 1 ] || echo "link: $f cita [[${link}]], que não existe"
    done < <(grep -oE '\[\[[^]]+\]\]' "$f" | sed -E 's/^\[\[(.*)\]\]$/\1/' | sort -u)

    case "$f" in
        project_*|project-*)
            if ! grep -qiE 'apagar|consolidar|delete|remove' "$f"; then
                echo "condição de morte: $f é project_ sem dizer quando apagar/consolidar"
            fi
            ;;
    esac
done

exit 0

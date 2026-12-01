---
name: faxina
description: Faxina da memória persistente do projeto atual: o agente faxina-memoria propõe o que apagar, mesclar ou manter, e só aplica o que você aprovar.
disable-model-invocation: true
---

# /faxina

Esta skill **coordena**. Quem lê os arquivos, confere PRs e aplica é o subagente
`nuunes:faxina-memoria`. Você não lê a memória aqui; só mostra a tabela, colhe a
aprovação e confere o resultado.

## Higiene de memória

- Memória `project_` de trabalho em andamento nasce com condição de morte explícita ("apagar/consolidar quando: PR #X mergear"). Sem condição clara, provavelmente é estado do repo, não memória.
- Acima de 60 arquivos, proponha consolidar: verifique os PRs citados com `gh`, mescle duplicatas num arquivo mais denso, delete os resolvidos e corrija os `[[links]]` órfãos.
- Deletar, não arquivar.

## 0. Preparar

- Script do lint: `lint=<Base directory for this skill>/scripts/memory-lint.sh`, com o caminho absoluto que o Claude Code informa ao carregar esta skill.
- Pasta: `d=~/.claude/projects/$(pwd | sed 's|[^a-zA-Z0-9]|-|g')/memory`. Se não existir, avise e pare.
- Rede de segurança antes de qualquer análise. Se `git -C "$d" rev-parse` falhar:
  `git -C "$d" init -q && git -C "$d" add -A && git -C "$d" commit -qm "chore: memoria antes da faxina"`.
  Se `git config user.email` estiver vazio, use `-c user.name=claude -c user.email=claude@localhost` no commit.
  Se já for git mas tiver mudanças soltas, commite-as do mesmo jeito.
- Rode `"$lint" "$d"` e guarde a saída.

## 1. Propor

Dispare o agente `faxina-memoria` (Agent tool, `subagent_type: nuunes:faxina-memoria`) com:
a pasta, o caminho absoluto de `$lint` (o agente não sabe onde o plugin está), `fase: propor`, a saída do lint e, se existir, o repo GitHub do projeto
(`git remote get-url origin`). Mostre ao usuário a tabela exatamente como veio.

## 2. Aprovar

Espere a resposta. "ok" aprova tudo; "ok menos X" tira linhas; "não" encerra sem mudar
nada. Nunca interprete silêncio como aprovação. Monte a lista aprovada só com as linhas
DELETAR, MERGEAR e AJUSTAR que sobraram, mais as correções mecânicas.

## 3. Aplicar

Mande ao **mesmo** agente (SendMessage) `fase: aplicar` com a lista aprovada. Ele tem a
análise no contexto e não precisa refazer nada.

## 4. Conferir

Não confie no relato do agente. Rode:
- `"$lint" "$d"` (tem que sair vazio);
- `git -C "$d" log -1 --oneline` e `ls "$d"/*.md | grep -vc MEMORY.md`.

Relate em poucas linhas: antes → depois, o que saiu, o que foi mesclado e o hash. Se o
lint ainda apontar algo ou alguma linha aprovada não foi aplicada, diga qual e por quê.

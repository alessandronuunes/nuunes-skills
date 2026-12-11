# nuunes-skills

Coleção pessoal de skills reutilizáveis para Claude Code, empacotadas no plugin `nuunes`. Instalou uma vez, toda skill nova que entrar aqui chega sozinha na atualização, com alias namespaced (`nuunes:nome-da-skill`) que nunca colide com skill local. Não é um repositório de nicho único — reúne o que for útil no dia a dia: escrita, debug, review, entrega, e o que mais for entrando.

## Skills

### escrita-ptbr (Linguagem humana)

Escreve, revisa e audita artigos, posts, tutoriais e guias em PT-BR com voz humana — foco em ritmo de frase, pontuação e tom autoral, sem cara de texto gerado por máquina. Três modos de operação: escrever do zero, edição cirúrgica de texto existente e detecção de padrões de IA sem alterar nada.

Arquivos:

- `skills/escrita-ptbr/SKILL.md` — instruções principais, modos de operação e checklist
- `skills/escrita-ptbr/eval.md` — checagens objetivas de passa ou não passa que a skill roda sobre a própria saída
- `skills/escrita-ptbr/references/` — antipadrões, pontuação/ritmo, voz e calibração

### browser-debug (Debug de front-end no Chrome)

Investiga bugs de front-end direto no navegador — console, network e código até a causa raiz. Reproduz o problema, coleta evidência bruta, levanta hipóteses concorrentes e descarta por evidência, não por intuição. Nunca faz ação destrutiva nem dispara dialogs nativos do browser.

Arquivos:

- `skills/browser-debug/SKILL.md` — ordem de investigação, regras rígidas e formato do relatório final
- `skills/browser-debug/eval.md` — checklist de sucesso do dispatch
- `agents/browser-debug.md` — o mesmo fluxo como subagente (`nuunes:browser-debug`, Sonnet, `maxTurns: 80`, sem Write nem Edit), um fluxo por disparo, com orçamento de turnos e relatório final

### revisar-pr (Code review de PR feita com IA)

Revisa PRs de outro dev, com foco em código gerado por IA: se quebra produção, se segue o padrão que o repo já tem, se reutiliza em vez de inventar (helper do framework, componente da lib de UI) e se um humano consegue manter sem IA. A skill coordena e dispara um subagente `revisor-pr` (Sonnet) por repo, em paralelo; o subagente roda os gates num worktree de review, valida cada achado antes de reportar e devolve um relatório por PR com nível (bloqueante, deve ajustar, sugestão). Nada é postado no GitHub sem confirmação.

Autor padrão, repos, pastas locais e repos que conversam entre si ficam fora do repositório, em `~/.claude/revisar-pr.local.md` (opcional).

Arquivos:

- `skills/revisar-pr/SKILL.md` — coordenação: o que revisar, disparo dos agentes, conferência e entrega
- `skills/revisar-pr/eval.md` — checklist de sucesso do review
- `agents/revisor-pr.md` — o subagente: checklist completo, validação dos achados e formato do relatório

### faxina (Faxina da memória do projeto)

Faxina da memória persistente do projeto atual, só quando chamada (`/faxina`). A skill coordena; o subagente `nuunes:faxina-memoria` (Sonnet) lê a pasta de memória, confere PRs e tags com `gh` e `git`, e propõe uma tabela do que apagar, mesclar, ajustar ou manter, cada linha com a prova. Só aplica o que o dono aprovar, depois de criar um commit de segurança na pasta da memória. Regra: memória `project_` nasce com condição de morte, acima de 60 arquivos consolida, deleta em vez de arquivar.

Arquivos:

- `skills/faxina/SKILL.md` — preparar, propor, aprovar, aplicar e conferir
- `skills/faxina/scripts/memory-lint.sh` — checagens mecânicas (contagem, índice, `name:`, `[[links]]` órfãos, `project_` sem condição de morte); sempre sai com 0, e os testes estão em `scripts/tests/run.sh`
- `agents/faxina-memoria.md` — o subagente que propõe e aplica

### deliver (Entrega de ponta a ponta)

Leva um bug, feature, ticket ou spec até o fim: dimensiona o trabalho (pequeno, só documentos, médio ou grande), escolhe o modelo mais barato que ainda é seguro para a sessão e para cada agente, e segue o ritual do tamanho com TDD visível no git, revisão e verificação feitas por agentes que nunca viram a conversa, fix rounds em lote (no máximo três) e merge na branch base quando tudo passou. Toda decisão em aberto é fechada com o dono (`grilling`) antes do primeiro agente, e a tela tem lugar aprovado antes do lote que a constrói. As tarefas são agrupadas em lotes de até quatro numa branch só: cada lote é construído rodando só os testes afetados e revisado às cegas no checkout local, sem push, antes do seguinte; o gate, a verificação e o CI rodam uma vez, e a suíte completa roda só no CI (sem CI, uma vez no SHA final), numa PR única por entrega, porque a CI é lenta. Depende do plugin `mattpocock-skills` (`grilling`, `diagnosing-bugs`, `prototype`, `codebase-design`, `tdd`, `pr`). A sessão lidera e delega; quem escreve código e teste são os agentes. Nada depende de o dono testar à mão, e o relatório final começa com `STATUS: MERGED`, `READY` ou `BLOCKED`.

A skill guarda o processo; os fatos de cada repo (qual agente faz cada papel, comandos, gates antes do push, branch base, bot de review, método de merge) ficam no perfil do repo, `.claude/deliver.md`. O formato do perfil está em `skills/deliver/references/profile.md`; sem perfil, a skill monta um a partir do repo e propõe ao dono.

Arquivos:

- `skills/deliver/SKILL.md` — dimensionamento, modelo da sessão, leitura do perfil, fluxo e relatório final
- `skills/deliver/references/` — regras com o porquê de cada uma, formato do perfil, modelos por papel, exemplos por tamanho e checklist de review
- `skills/deliver/scripts/` — checagens mecânicas que devolvem uma linha de veredito: ordem do commit de teste, espera do bot de review e condições de merge consultáveis no `gh` e o `job-cost.sh`, que lê os transcripts da sessão e dos subagentes e devolve o custo em US$ por agente e por modelo, com as retomadas frias (chamada que pagou o contexto de novo porque o cache expirou); a tabela de preços é o `scripts/prices.json`, editável. Testes em `scripts/tests/run.sh`
- `skills/deliver/evals/` — casos de teste com fixtures de repos fictícios: os que só leem e três de comportamento (bug do começo ao fim, merge bloqueado, modelo acima do pin), que criam um repo git de verdade com um `gh` de mentira e só rodam com `--scaffold` e com `--allow-tools Bash Write Edit` (sem isso a sessão não executa nada e o caso reprova); rodar custa dinheiro, uns US$ 0,3 a 0,8 por caso: `claude plugin eval skills/deliver --case '<nome>' --scaffold --allow-tools Bash Write Edit --runs 1 --ablation none --max-cost-usd 3 --no-publish --trust-plugin --keep-temp` (um caso por comando; `--case` não aceita chaves). O scaffold copia o git do Xcode para `.tools/` porque o `/usr/bin/git` não roda dentro do sandbox do eval; os relatórios ficam em `skills/deliver/evals/results/`, ignorado pelo git
- `hooks/` — o hook `PreToolUse` `agent-model-guard.sh`, que recusa a chamada de agente com `model` acima do pin do frontmatter do agente (testes em `hooks/tests/run.sh`); só chega com o plugin instalado
- `agents/advisor.md` — consultor (Opus, só leitura): decide a dúvida que travou a sessão ou um agente, ou devolve `OWNER` quando a decisão é do dono
- `agents/blind-reviewer.md` — revisor cego principal (Opus), em dois eixos: padrões do repo e spec
- `agents/blind-verifier.md` — verificador cego (Sonnet): cita o CI verde do SHA e roda só os testes tocados em ambiente próprio (num repo sem CI, roda as checagens completas), mapeia cada AC para evidência e tenta quebrar pelo menos cinco
- `agents/ci-watcher.md` — espera o CI (Haiku) e devolve um veredito curto
- `agents/design-critic.md` — crítica visual cega (Sonnet) a partir de screenshots

Cada repo que usar a `deliver` precisa do seu `.claude/deliver.md`. Agente sem definição ou sem pin não é recusado (`AGENT_MODEL_GUARD_DEFAULT=<modelo>` impõe um pin a quem não tem), e agentes disparados dentro de script de `Workflow` ficam fora do alcance do hook. Os quatro agentes são genéricos e chegam com o plugin como `nuunes:blind-reviewer`, `nuunes:blind-verifier`, `nuunes:ci-watcher` e `nuunes:design-critic`.

## Instalação

### Como plugin do Claude Code (recomendado)

Dentro do Claude Code:

```
/plugin marketplace add alessandronuunes/nuunes-skills
/plugin install nuunes
```

Cada skill fica disponível com o alias `nuunes:nome-da-skill` (ex: `nuunes:escrita-ptbr`, `nuunes:browser-debug`, `nuunes:revisar-pr`, `nuunes:deliver`, `nuunes:faxina`). Se você tiver outro plugin chamado `nuunes` em outro marketplace, desambigue com `/plugin install nuunes@nuunes`.

### Com a CLI de skills

```bash
npx skills add alessandronuunes/nuunes-skills
```

### Manual

Copie a pasta da skill desejada (ex: `skills/escrita-ptbr/`, `skills/browser-debug/`) para o diretório de skills do seu agente (por exemplo, `~/.claude/skills/`). A `revisar-pr` precisa também do subagente: copie `agents/revisor-pr.md` para `~/.claude/agents/`. A `deliver` precisa dos quatro: copie `agents/blind-reviewer.md`, `agents/blind-verifier.md`, `agents/ci-watcher.md` e `agents/design-critic.md` para `~/.claude/agents/` (e crie o `.claude/deliver.md` do repo), mais a pasta `skills/deliver/scripts/` junto da skill. A `browser-debug` ganha o agente `agents/browser-debug.md`, e a `faxina` precisa de `skills/faxina/` inteira e de `agents/faxina-memoria.md`. O hook de guarda de modelo (`hooks/`) só funciona com o plugin instalado: na cópia manual nada recusa modelo acima do pin, e a regra de não passar `model` fica com a sessão.

# SDR, automações de etapa e canal → funil — plano e decisões

Continuação do [Kanban de Leads](kanban-leads-plano.md). Branch `develop`.
Ambiente local: `docker compose` na raiz do repositório (http://localhost:3000).

## Pedido (03/12/2026)

1. Rodízio de atendimento: verificar se a plataforma já faz.
2. Tela de SDR (fila de qualificação + métricas).
3. Lógica de finalização e inicialização de leads.
4. Automações na mudança de etapa do funil.
5. Chat Web: site de exemplo com o widget, para demonstração ao cliente.
6. Distribuição: cada canal (caixa de entrada) alimenta um funil.

Escolhas do usuário:

- SDR: fila **e** métricas na mesma tela.
- Finalização: ao **resolver** a conversa, perguntar Ganho/Perdido (com motivo da perda).
  Se o contato voltar a escrever depois, nasce um lead novo.
- Automações: configuradas **na própria etapa** ("ao entrar nesta etapa").
- Canal → funil: **cada caixa de entrada tem um funil** (e etapa de entrada). Sem configuração,
  continua indo para o primeiro funil.

## 1. Rodízio — o que já existe

O Chatwoot já faz rodízio (round robin) **por caixa de entrada**:

- Configurações → Caixas de entrada → (caixa) → Colaboradores → **Ativar atribuição automática**.
- Só entram no rodízio os **agentes membros da caixa**, **online** e com "Aceitar conversas" ligado
  (menu do avatar, canto inferior esquerdo).
- Com `assignment_v2` (ligado por padrão em `config/features.yml`), a distribuição roda num job;
  conversas abertas sem atividade há mais que o limite da política não são redistribuídas.

Lacuna do fork: o responsável do **lead** era copiado da conversa só na criação (e o lead
automático é criado em paralelo à atribuição, então podia ficar sem responsável). Correção:
quando a conversa muda de responsável, os leads abertos vinculados a ela acompanham.

## Modelo de dados (novo)

| Tabela | Colunas |
|---|---|
| `kanban_inbox_routes` (novo) | account_id, inbox_id (único), stage_id — caixa → etapa de entrada (o funil vem da etapa) |
| `kanban_stages` | + `qualification` boolean (etapa da fila do SDR), + `on_enter_actions` jsonb (automações) |
| `leads` | + `lost_reason` string |
| `lead_events` (novo) | account_id, lead_id, kind (created/moved/qualified/disqualified/won/lost), from_stage_id, to_stage_id, actor_id (usuário), owner_id (responsável do lead no momento), created_at |

## Decisões

- **D60 — Rota canal → funil numa tabela própria** (`kanban_inbox_routes`), não em `inboxes`,
  para não mexer em tabela do núcleo do Chatwoot (merges do upstream). Uma caixa tem no máximo um
  funil (índice único); escolher outro funil para a caixa move a rota. A configuração fica no
  quadro do funil (engrenagem → Canais), junto do resto da configuração do Kanban; só admin.
- **D61 — Lead aberto é único por contato e por funil** (antes: por contato). Com canais em funis
  diferentes, o mesmo contato pode ter oportunidades em funis diferentes.
- **D62 — Inicialização.** Conversa criada **ou reaberta**: se o contato já tem lead aberto no
  funil da caixa, a conversa é vinculada a esse lead (o card abre a conversa atual e mostra as não
  lidas dela); senão nasce um lead novo na etapa de entrada. Grupos `@g.us` continuam fora.
- **D63 — Finalização.** `POST /leads/:id/close { result: won|lost, lost_reason, value }` move o
  lead para a primeira etapa do tipo correspondente do funil (422 se o funil não tiver). Ao
  resolver a conversa, se houver lead aberto vinculado, abre a janela "Finalizar lead":
  Ganho (valor opcional), Perdido (motivo obrigatório) ou "Manter lead aberto".
- **D64 — Motivos de perda**: lista fixa (Preço, Sem resposta, Comprou do concorrente, Sem
  interesse, Fora do perfil) + "Outro" com texto livre. Gravado como texto em `lost_reason`.
- **D65 — Automações de etapa** ficam em `kanban_stages.on_enter_actions` (mesmo formato
  `{action_name, action_params}` das Automações do Chatwoot). Rodam num job (Sidekiq) quando o
  lead **entra** na etapa (criação ou mudança de etapa). Ações: enviar mensagem, nota privada,
  atribuir agente, atribuir time, rodízio no time, etiqueta, prazo em N dias, webhook
  (`send_message`, `add_private_note`, `assign_agent`, `assign_team`, `round_robin_team`, `add_label`,
  `due_in_days`, `send_webhook_event`). Ações de
  conversa são ignoradas se o lead não tiver conversa.
- **D66 — Rodízio no time** (automação): candidatos = membros do time que também são membros da
  caixa da conversa (o Chatwoot exige isso para atribuir); a vez é um contador no Redis por
  etapa. Não exige que o agente esteja online (é passagem de bastão SDR → vendedor).
- **D67 — Fila do SDR = leads abertos em etapas marcadas como "qualificação"**. Funis novos marcam
  "Novo" e "Qualificando"; a migração marca a 1ª etapa de cada funil e as que se chamam
  "Qualificando".
- **D68 — Qualificar / desqualificar.** Sair de uma etapa de qualificação para uma etapa aberta
  não-qualificação ou Ganho = **qualificado**; ir para Perdido = **desqualificado**. Gravado em
  `lead_events` com o responsável do momento (`owner_id`), que é quem recebe o crédito nas
  métricas, mesmo que uma automação passe o lead para outro agente logo depois.
- **D69 — Métricas do SDR (período)**: leads recebidos (criados no período), qualificados,
  desqualificados, taxa de qualificação (qualificados ÷ (qualificados + desqualificados)),
  tempo médio da 1ª resposta (conversas dos leads criados no período) e tamanho atual da fila.
  Total e por agente.
- **D70 — Site de demonstração** feito à mão (HTML estático em `demo/site-exemplo/`), sem v0 nem
  Lovable: sem marca d'água, sem conta externa e reutilizável para vários clientes (nome, cores,
  URL do CRM e token do widget ficam num bloco de configuração no topo).

## Status

- [x] Ambiente local (Docker; ver "Ambiente local" abaixo)
- [x] Back-end (migração, modelos, listener, job, controllers)
- [x] Front-end (canais, automações, finalizar lead, tela SDR)
- [x] Site de demonstração (`demo/site-exemplo/`)
- [x] Testes: 43 exemplos rspec novos, vitest e eslint nos arquivos alterados, fluxo completo no navegador

## Limitações conhecidas

- A janela Ganho/Perdido só aparece no botão Resolver (e no atalho). Resolver em massa e
  resolver pelo menu de contexto da lista resolvem a conversa sem perguntar; o lead fica aberto.
- Automações de etapa rodam no Sidekiq (fila `medium`); sem o worker rodando elas não disparam.
- O rodízio por time (`round_robin_team`) só escolhe agentes que são membros da caixa da conversa
  (ou administradores); se nenhum servir, a ação é ignorada.

## Ambiente local (Windows + Docker)

- Clonar com finais de linha LF (`core.autocrlf=false`, `core.eol=lf`), senão os scripts dos containers quebram.
- `docker-compose.override.yaml` (fora do git): senha do Postgres, `VITE_RUBY_HOST=0.0.0.0` no vite,
  `VITE_RUBY_HOST=vite` no rails e `__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS=vite`.
- Migrar com `ANNOTATERB_SKIP_ON_DB_TASKS=1` para o annotate não reescrever modelos sem relação.
- O widget do chat precisa do SDK compilado: `docker compose exec vite pnpm build:sdk`
  (gera `public/packs/js/sdk.js`, fora do git).

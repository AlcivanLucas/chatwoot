# Kanban de Leads — plano de implementação e registro de decisões

Fork: `AlcivanLucas/chatwoot`, branch `develop`. Clone local: `~/chatwoot-fork`.
Ambiente de teste: `~/chatwoot-local` (docker compose, http://localhost:3100).

> O usuário pediu execução autônoma: toda decisão tomada sem consulta fica na
> seção **Decisões** abaixo, com o motivo. O andamento fica na seção **Status**.

## Objetivo (pedido do usuário, 01/12/2026)

1. Vários **funis (pipelines)**, como submenus de "Kanban" no menu lateral.
   Clicar em "Kanban" mostra todos os funis (visão geral). A ordem dos funis é
   configurável pelo usuário.
2. Card no estilo **Kommo CRM**: nome do contato, título do lead, valor, tags,
   data de criação do lead, indicador de prazo/tarefa, avatar com ícone do canal.
3. Entidade **Lead** (oportunidade de venda). Um contato pode ter vários leads.
   Lead vinculado a contato.
4. Entidade **Cliente**: uma pessoa/empresa que agrupa vários contatos
   (ex.: o mesmo cliente com um número Claro e um número Vivo). Leads dos
   contatos aparecem no cliente.
5. Modal de **novo lead** legível, com **busca de contato** e atalho para
   **cadastrar contato** sem sair do modal.

## Modelo de dados

| Tabela | Colunas principais |
|---|---|
| `kanban_pipelines` (novo) | account_id, name, position, timestamps |
| `kanban_stages` (existente) | + `pipeline_id` (obrigatório), + `kind` (`open`/`won`/`lost`, int enum, default open) |
| `customers` (novo) | account_id, name, email, phone_number, notes, timestamps |
| `contacts` (existente) | + `customer_id` (nullable) |
| `leads` (novo) | account_id, pipeline_id, stage_id, contact_id, customer_id (denormalizado, nullable), conversation_id (nullable), assignee_id (nullable), title, value decimal(12,2), priority (enum low/medium/high/urgent, nullable), due_on date, position int, closed_at, timestamps |
| conversations | remover `kanban_stage_id`, `deal_value`, `kanban_due_on` (nunca foram para produção) |

Tags do lead: reaproveitam os **rótulos (labels) da conta** do Chatwoot,
via `acts_as_taggable_on :labels` (mesmo mecanismo de conversas/contatos).

## Contrato da API (base `/api/v1/accounts/:account_id`)

Pipelines
- `GET /kanban_pipelines` → `{ payload: [{ id, name, position, leads_count, total_value, stages: [{ id, name, color, position, kind }] }] }` (ordenado por position)
- `POST /kanban_pipelines` `{ pipeline: { name } }` → cria com etapas padrão
- `PATCH /kanban_pipelines/:id` `{ pipeline: { name } }`
- `DELETE /kanban_pipelines/:id` (não permite apagar o último funil)
- `POST /kanban_pipelines/reorder` `{ ids: [3,1,2] }`
- `GET /kanban_pipelines/:id/board?assignee_id=&inbox_id=&label=&q=` →
  `{ pipeline: {id,name}, stages: [{ id, name, color, kind, position, total, value, leads: [card] }] }`

Etapas
- `POST /kanban_pipelines/:pipeline_id/stages` `{ stage: { name, color, kind } }`
- `PATCH /kanban_pipelines/:pipeline_id/stages/:id` `{ stage: { name, color, kind } }`
- `DELETE /kanban_pipelines/:pipeline_id/stages/:id` (leads vão para a 1ª etapa; não apaga a última)
- `POST /kanban_pipelines/:pipeline_id/stages/reorder` `{ ids: [...] }`

Leads
- `GET /leads?contact_id=&customer_id=&conversation_id=` → `{ payload: [card] }`
- `GET /leads/:id` → card
- `POST /leads` `{ lead: { title, pipeline_id, stage_id, contact_id, conversation_id, assignee_id, value, priority, due_on, labels: ["vip"] } }` → card
- `PATCH /leads/:id` (mesmos campos) → card
- `DELETE /leads/:id`
- `POST /leads/:id/move` `{ stage_id, position }` → card

Card (JSON)
```json
{ "id": 1, "title": "Frete SP-Teresina", "value": "450.0", "priority": "high",
  "due_on": "2026-12-03", "position": 0, "created_at": 1764633600,
  "last_activity_at": 1764633600, "labels": ["vip"], "unread": 2,
  "pipeline_id": 1, "stage_id": 3,
  "contact": { "id": 9, "name": "Ana", "thumbnail": "", "phone_number": "+5586..." },
  "customer": { "id": 2, "name": "Ana Transportes" },
  "conversation_id": 42,
  "inbox": { "id": 2, "name": "WhatsApp", "channel_type": "Channel::Api" },
  "assignee": { "id": 1, "name": "Alcivan", "thumbnail": "" } }
```
`conversation_id` é o **display_id** da conversa (o que a rota do front usa).
`inbox` vem da conversa vinculada (ou da última conversa do contato).

Clientes
- `GET /customers?q=&page=` → `{ payload: [{ id, name, email, phone_number, contacts_count, leads_count }], meta: { count, page } }`
- `GET /customers/:id` → `{ id, name, email, phone_number, notes, contacts: [{id,name,phone_number,thumbnail}], leads: [card] }`
- `POST /customers` `{ customer: { name, email, phone_number, notes, contact_ids: [] } }`
- `PATCH /customers/:id`, `DELETE /customers/:id` (desvincula contatos, não apaga)
- `POST /customers/:id/contacts` `{ contact_id }` / `DELETE /customers/:id/contacts/:contact_id`

Contatos (já existem no Chatwoot): `GET /contacts/search?q=` e `POST /contacts`.

Endpoints antigos `/kanban`, `/kanban/move`, `/kanban/cards`, `/kanban_stages` são removidos.

## Fases

| Fase | O quê | Quem |
|---|---|---|
| 0 | Plano, contrato e decisões (este arquivo) | coordenador |
| 1 | Back-end: migrations, models, controllers, rotas, auto-lead, backfill, smoke tests no container | subagente back-end |
| 2 | Front-end: APIs JS, store, rotas, menu com submenus, visão geral, quadro estilo Kommo, modal de lead com busca/cadastro de contato, gestão de funis/etapas, tela de Clientes, leads no painel da conversa | subagente front-end (em paralelo com a 1, contra o contrato acima) |
| 3 | Integração: build da imagem, migrations, testes de API e no navegador, correções | coordenador |
| 4 | Commit/push no `develop` e relatório final | coordenador |

## Decisões

- **D1 — Card passa a ser Lead, não conversa.** Um contato pode ter várias
  oportunidades; a conversa vira um vínculo opcional do lead. Clicar no card
  abre a conversa vinculada (ou a mais recente do contato); sem conversa, abre
  o contato.
- **D2 — "Cliente" é entidade nova (`customers`), não reaproveita "Empresas".**
  `Company` do Chatwoot é organização B2B e pode depender de feature flag; o
  pedido é agrupar números de uma mesma pessoa/cliente. Contato tem no máximo
  um cliente (`contacts.customer_id`).
- **D3 — Tags = rótulos da conta.** Evita um segundo cadastro de etiquetas e
  já tem cor e tela de gestão no Chatwoot.
- **D4 — Lead automático.** Quando chega uma conversa nova de um contato sem
  lead aberto (etapa `open`), cria um lead no **primeiro funil** (ordem do
  usuário), primeira etapa, título = nome do contato, vinculado à conversa.
  Grupos de WhatsApp (identifier terminando em `@g.us`) não geram lead.
- **D5 — Backfill.** Migração cria o funil "Pipeline de Vendas" com as etapas
  existentes e converte as conversas que já estavam no Kanban (e as abertas
  sem etapa, exceto grupos) em leads. Depois remove as colunas antigas de
  `conversations` (elas só existiram no ambiente local).
- **D6 — Permissões.** Todos os usuários da conta veem e movem leads (é um CRM
  compartilhado). Criar/renomear/reordenar/apagar funis e etapas: só
  administrador.
- **D7 — Tipos de etapa.** `open`, `won` (ganho), `lost` (perdido). Mover para
  won/lost preenche `closed_at`; voltar para open limpa.
- **D8 — Ordem dos cards** por `position` dentro da etapa (arrastar reordena);
  novos leads entram no topo.
- **D9 — Prioridade** fica no lead (não na conversa), com os mesmos valores do
  Chatwoot para reaproveitar o ícone.

## Status

- [x] Fase 0 — plano escrito
- [x] Fase 1 — back-end
- [x] Fase 2 — front-end
- [x] Fase 3 — integração e testes (02/12/2026)
- [x] Fase 4 — commit e relatório

## Fase 3 — integração (coordenador)

Resultado no ambiente local (http://localhost:3100), com a imagem `chatwoot-fork:local` gerada a partir deste código:

- **Smoke test** (`script/kanban_smoke.rb`): 23 verificações, `SMOKE OK`.
- **API**: 65 verificações HTTP (funis, etapas, quadro com filtros, leads, clientes e permissões), sem falha nem erro 500.
- **Navegador** (Chromium headless via Playwright, logado com um administrador de teste):
  - menu "Kanban" com os submenus "Visão geral" e um item por funil;
  - visão geral dos funis e quadro no estilo Kommo;
  - modal "Novo lead" com busca de contato e "Cadastrar contato" inline;
  - criação de cliente e tela de detalhe;
  - lead criado pelo modal com valor; arrastar entre colunas atualiza os totais;
  - seção "Leads" no painel da conversa.
- Erros no console: só os que já existiam e não vêm da feature (`/enterprise/.../limits` 404 e websocket apontando para `localhost`).
- Os dados de teste (lead e cliente) foram apagados.

### Decisões da Fase 3

- **D40 — Não publiquei na VPS de produção.** O Chatwoot da VPS recebe o WhatsApp real da empresa, e o build ocupa a VPS compartilhada por uns 30 a 40 minutos. Quando você validar no local, é só fazer o Redeploy na Coolify (app `chatwoot-fork`). As migrations rodam sozinhas no início, e o backfill cria o funil "Pipeline de Vendas" com os leads das conversas abertas.
- **D41 — Usuário de teste local.** Para o teste no navegador criei um administrador só no Chatwoot local (`kanban.teste@example.test`). A senha, gerada aleatoriamente, está em `~/chatwoot-local/.env.test-user`. Pode apagar esse usuário em Configurações → Agentes quando quiser.
- **D42 — Etapa "Nova etapa".** No banco local sobrou uma 7ª etapa "Nova etapa", criada durante os seus testes da versão anterior. Mantive, porque pode ter sido intencional; ela pode ser apagada pela engrenagem do quadro.
- **D43 — Scripts de teste visual.** Ficam em `~/chatwoot-local/pw/` (fora do repositório). Para rodar de novo, use `docker run ... mcr.microsoft.com/playwright:v1.49.1-noble`; o comando está no histórico desta sessão.

### Pendências conhecidas (não bloqueiam o uso)

- Ao arrastar com busca ou filtro ativo, a posição enviada é a da lista exibida. O quadro recarrega em seguida e a ordem final pode diferir um pouco da que você soltou.
- Datas e valores estão sempre em pt-BR e R$.
- Ao apagar, a confirmação usa `window.confirm` do navegador.
- rspec e rubocop não foram rodados (a imagem de produção não tem as gems de teste). O lint e os specs do front-end passaram.

## Fase 1 — notas do back-end

### Arquivos

Novos:
- `db/migrate/20261202130000_create_kanban_pipelines_customers_leads.rb` — tabelas `kanban_pipelines`, `customers`, `leads`; `kanban_stages.pipeline_id`/`kind`; `contacts.customer_id`.
- `db/migrate/20261202130100_backfill_kanban_leads.rb` — D5 com classes leves; depois torna `kanban_stages.pipeline_id` obrigatório.
- `db/migrate/20261202130200_remove_kanban_columns_from_conversations.rb` — remove `kanban_stage_id`, `deal_value`, `kanban_due_on`.
- `app/models/kanban_pipeline.rb`, `app/models/customer.rb`, `app/models/lead.rb` (labels via `Labelable`, igual a Conversation/Contact).
- `app/models/concerns/kanban_positionable.rb` — `reorder_by_ids!(ids)`: um UPDATE com CASE, escopado pela relação.
- `app/builders/lead_cards_builder.rb` — JSON do card; preload + não lidas agrupadas (`reorder(nil)`) + inbox de fallback em uma query (`DISTINCT ON`). Número de queries constante (7) independente da quantidade de leads.
- `app/listeners/kanban_lead_listener.rb` — D4; registrado em `AsyncDispatcher#listeners` (roda no Sidekiq).
- `app/controllers/api/v1/accounts/kanban_pipelines_controller.rb`, `kanban_pipelines/stages_controller.rb`, `leads_controller.rb`, `customers_controller.rb`.
- `script/kanban_smoke.rb` — smoke test (transação desfeita no fim).

Alterados: `app/models/kanban_stage.rb` (pipeline, `kind` enum, sem `default_scope`), `account.rb`, `contact.rb`, `conversation.rb` (sai `belongs_to :kanban_stage`, entra `has_many :leads`), `user.rb` (`assigned_leads`), `app/dispatchers/async_dispatcher.rb`, `config/routes.rb`, `db/schema.rb` (conferido com `db:schema:dump` do container: as tabelas do kanban batem exatamente).

Removidos: `kanban_controller.rb`, `kanban_stages_controller.rb` e as rotas `/kanban*` e `/kanban_stages` (agora 404).

### Decisões adicionais

- **D11 — Backfill.** Etapas cujo nome começa com "Ganh"/"Perd" viram `won`/`lost`. Conversas com etapa viram um lead cada. Conversas não resolvidas (aberta/pendente/adiada, o que o quadro antigo mostrava) sem etapa viram **um** lead por contato (a mais recente), só se o contato ainda não tiver lead. Título = nome do contato (ou "Conversa #N"). Rótulos das conversas não são copiados para os leads.
- **D12 — `conversation_id` de entrada também é display_id** (POST/PATCH `/leads` e `GET /leads?conversation_id=`), simétrico ao card.
- **D13 — Lead automático** copia `assignee_id` da conversa; título = nome do contato, senão telefone, senão "Lead". Conta sem funil ganha "Pipeline de Vendas" com as 6 etapas padrão no primeiro `GET /kanban_pipelines` ou no primeiro lead automático. O listener engole e reporta exceções (ChatwootExceptionTracker) para não interromper os outros listeners do Wisper.
- **D14 — Padrões do POST /leads.** Sem `stage_id`: 1ª etapa do `pipeline_id` (ou do primeiro funil). Sem `title`: nome do contato. Sem `contact_id` mas com `conversation_id`: contato da conversa. `PATCH` com `stage_id` muda de etapa mas não reposiciona (para isso, `move`).
- **D15 — Clientes.** Todos os usuários gerenciam (D6 só restringe funis/etapas). `PATCH` com `contact_ids` substitui o conjunto de contatos; sem a chave, não mexe. POST/PATCH/vincular/desvincular respondem com o mesmo JSON de `GET /customers/:id`. 25 por página, ordem por nome. Vincular contato que já é de outro cliente o move. `leads.customer_id` é atualizado junto ao vincular/desvincular.
- **D16 — Valores.** `value`, `total_value` e `value` da etapa saem como string decimal (`"450.0"`, `"0.0"` quando vazio). `leads_count`/`total_value` do funil contam todos os leads (abertos e fechados).
- **D17 — Respostas e erros.** POST/PATCH de funil retornam `{id,name,position,stages}`; POST/PATCH de etapa retornam a etapa; DELETE e reorder retornam 200 sem corpo. Não-admin em funis/etapas: 403. Apagar último funil/última etapa: 422 `{error}`. Validação (ex.: `kind`/`priority` inválidos): 422. IDs fora da conta: 404.
- **D18 — Exclusões.** Apagar contato apaga os leads dele (`destroy_async`); apagar conversa mantém o lead e zera `conversation_id`; remover usuário zera `assignee_id`; apagar funil apaga seus leads e etapas; mudar o `kind` de uma etapa recalcula `closed_at` dos leads dela.
- **D19 — Não lidas** contam só a conversa vinculada ao lead (mensagens recebidas após `agent_last_seen_at`).

### Testes (containers locais)

- `db:migrate` OK. Backfill no banco local: 1 funil, 7 etapas (Ganho=won, Perdido=lost), 4 leads (2 de conversas com etapa + 2 contatos com conversa aberta; 8 conversas de grupo ignoradas).
- `bundle exec rails runner script/kanban_smoke.rb`: 23 verificações, `SMOKE OK` (funil padrão, reorder, cliente com 2 contatos, 2 leads no mesmo contato, topo, won→closed_at, volta para open, labels, auto-lead no 1º funil pela ordem do usuário, sem duplicar, grupo `@g.us` ignorado, listener registrado, chaves do card, inbox de fallback, apagar etapa/funil/cliente).
- Fluxo real: conversa criada no inbox de teste → Sidekiq → lead criado na etapa "Novo"; conversa de grupo → nenhum lead (dados de teste apagados depois).
- HTTP com token de admin (65 verificações, nenhuma falha, nenhum 500): pipelines GET/POST/PATCH/DELETE/reorder, etapas POST/PATCH/reorder/DELETE, board sem e com cada filtro e todos combinados, leads POST (D10 vinculou a conversa)/GET/PATCH/move/DELETE/index por contato/cliente/conversa, clientes CRUD + vincular/desvincular contato, 404/422 esperados. Com um agente temporário (removido depois): GET/board/move 200; criar funil, reordenar e criar etapa 403. Rotas antigas `/kanban` e `/kanban_stages`: 404. `/conversations`, `/contacts/:id` e `/labels` seguem 200.
- Não roda rspec (imagem de produção, sem gems de teste) nem rubocop; linhas dentro do limite de 150.

## Fase 2 — notas do front-end

### Arquivos

Novos:
- `app/javascript/dashboard/api/kanban.js` (reescrito): `kanbanPipelinesAPI` (CRUD, `board`, `reorder`, `createStage/updateStage/deleteStage/reorderStages`), `leadsAPI` (CRUD, `get(params)`, `move`), `customersAPI` (CRUD, `get(params)`, `linkContact`, `unlinkContact`) e `apiError()`. Axios global.
- `app/javascript/dashboard/store/modules/kanbanPipelines.js` (registrado em `store/index.js`).
- `routes/dashboard/kanban/`: `routes.js` (reescrito), `helpers.js` (+ `specs/helpers.spec.js`), `pages/KanbanOverview.vue`, `pages/KanbanBoard.vue`, `components/LeadCard.vue`, `components/LeadModal.vue`, `components/ContactPicker.vue`, `components/StagesManager.vue`, `components/ContactLeads.vue`.
- `routes/dashboard/customers/`: `routes.js`, `pages/CustomersIndex.vue`, `pages/CustomerShow.vue`.
- `i18n/locale/{en,pt_BR}/kanban.json` (chaves de topo `KANBAN` e `CUSTOMERS`).

Alterados: `routes/dashboard/dashboard.routes.js` (rotas de clientes), `components-next/sidebar/Sidebar.vue` (grupo Kanban + "Clientes" em Contatos + fetch dos funis), `routes/dashboard/conversation/ContactPanel.vue` (acordeão "Leads"), `composables/useUISettings.js` (item `leads` na ordem padrão do painel).

Removido: `routes/dashboard/kanban/KanbanIndex.vue`.

Rotas: `kanban_overview` (`/kanban`), `kanban_pipeline` (`/kanban/:pipelineId`), `customers_index` (`/customers`), `customers_show` (`/customers/:customerId`).

### Decisões do front-end

- **D20 — APIs num arquivo só** (`api/kanban.js`, com `eslint-disable max-classes-per-file`). Os três recursos andam juntos e compartilham `apiError`.
- **D21 — Store mínimo de funis.** Depois de cada escrita, recarrega a lista para trazer `leads_count`, `total_value` e etapas do servidor. O reorder é otimista: o menu muda antes da resposta e recarrega no fim.
- **D22 — Menu lateral.** "Kanban" virou grupo: "Visão geral" e os funis na ordem do store. Os itens dos funis ficam ativos pelo caminho (path). O fetch acontece no `onMounted` do Sidebar, junto com labels e caixas.
- **D23 — Formatos fixos em pt-BR/BRL** (`helpers.js`), qualquer que seja o idioma da interface. O fork é brasileiro e o valor é em reais.
- **D24 — Posição ao arrastar = índice na lista exibida.** Com busca ou filtro ativo, a posição gravada pode não bater com a lista completa. Depois de cada `move` o quadro recarrega: atualiza os totais e desfaz a mudança se a API falhou.
- **D25 — Prazo no card:** vencido em vermelho (com a data), hoje em verde-azulado ("Hoje"), amanhã "Amanhã", demais datas em cinza, sem prazo em âmbar ("Sem tarefas").
- **D26 — Cadastro rápido de contato.** O telefone é normalizado para E.164 (tira o que não é dígito e acrescenta "+"). O contato é selecionado logo após ser criado e só então vinculado ao cliente. Se o vínculo falhar, aparece apenas um alerta, para que uma nova tentativa não duplique o contato.
- **D27 — Seção "Leads" no painel da conversa.** Fica no fim da ordem padrão e começa fechada, como as outras seções. Quem já tem uma ordem salva recebe o item no fim (o merge já existia). "+ Novo lead" preenche o contato e o `conversation_id` (display_id).
- **D28 — Clientes sem feature flag CRM**, com as mesmas permissões de contatos (`administrator`, `agent`, `contact_manage`).
- **D29 — Gerir funis e etapas na UI é só para administradores** (`useAdmin`), coerente com D6. Agentes veem o quadro e criam, editam e movem leads.
- **D30 — Paginação de clientes com 25 por página**, igual ao `PER_PAGE` do back-end.
- **D31 — O modal envia `conversation_id` só na criação.** Editar o lead não altera o vínculo com a conversa.
- **D32 — Exclusões confirmadas com `window.confirm`**, como no quadro antigo, para não criar um diálogo de confirmação próprio.

### Validação

- Lint: `eslint --max-warnings 0` em todos os arquivos tocados — **ok** (0 erros, 0 avisos).
- Vitest: `kanban/specs/helpers.spec.js`, `useUISettings.spec.js`, `i18n/specs/index.spec.js` e specs do sidebar: **34 testes passando**.
- Build: `vite build` (container `node:24.22.1-alpine`, saída em `/tmp` do container) — **ok** (`built in 1m 4s`).
- `node_modules` está no `.dockerignore` (linha 13) e no `.gitignore`.
- Ainda não testado no navegador nem contra o back-end rodando (Fase 3).

## Link de convite de agente (02/12/2026)

**Pedido:** a produção não tem SMTP, então o convite de agente e o "Esqueceu a senha" nunca chegavam. O administrador agora vê o link e copia ele mesmo.

- **Onde aparece:**
  - Configurações → Agentes, ícone de corrente em cada agente;
  - automaticamente, logo depois de "Adicionar agente".
- **O que faz:** a janela mostra o link de criar senha (o mesmo do e-mail) e tem o botão "Copiar link". O link vale 6 horas, e gerar outro invalida o anterior.
- **Endpoint:** `POST /api/v1/accounts/:id/agents/:agent_id/invite_link`, só para administrador.

Decisões:

- **D50 — Quem pode receber o link.**
  - Convite pendente: sempre.
  - Usuário já verificado: só se for **agente** (não administrador) e estiver **só nesta conta**.
  - Nunca a própria conta do administrador nem um super admin.
  - Motivo: um administrador não deve conseguir assumir o acesso de outro administrador, nem de quem participa de outras contas.
- **D51 — Sem SMTP, não monta o e-mail de convite.** Montar o e-mail gera um novo token e invalidava o link exibido (bug encontrado no teste). Com `SMTP_ADDRESS` configurado, o e-mail segue normal, e a janela automática depois do cadastro não gera link, para não invalidar o do e-mail.
- **D52 — SMTP opcional no compose.** Ver `docker-compose.coolify.yaml`. Preencher na Coolify faz os e-mails voltarem a funcionar.

Teste local (navegador automatizado):

- cadastrar o agente abre a janela com o link;
- abrir o link deslogado, criar a senha e cair no painel;
- o agente fica "Verificado".

Teste da API:

- administrador verificado → 422;
- super admin → 422;
- agente → 200.

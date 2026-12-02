<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useRouter } from 'vue-router';
import Draggable from 'vuedraggable';
import { useMapGetter } from 'dashboard/composables/store';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CardPriorityIcon from 'dashboard/components-next/Conversation/ConversationCard/CardPriorityIcon.vue';
import KanbanAPI, { kanbanStages } from 'dashboard/api/kanban';

const router = useRouter();
const agents = useMapGetter('agents/getAgents');
const inboxes = useMapGetter('inboxes/getInboxes');
const inboxById = useMapGetter('inboxes/getInbox');

const stages = ref([]);
const loading = ref(true);
const error = ref('');
const filters = ref({ assignee_id: '', inbox_id: '' });
const modal = ref(null); // 'stages' | 'card' | 'edit'
const form = ref({});

const PRIORITIES = {
  urgent: 'Urgente',
  high: 'Alta',
  medium: 'Média',
  low: 'Baixa',
};
const CHANNEL_COLORS = {
  whatsapp: 'bg-green-500',
  instagram: 'bg-pink-500',
  email: 'bg-blue-500',
  facebook: 'bg-blue-600',
  telegram: 'bg-sky-500',
  site: 'bg-n-slate-9',
  sms: 'bg-amber-500',
};

const money = v =>
  Number(v || 0).toLocaleString('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  });

const totalCards = computed(() =>
  stages.value.reduce((sum, s) => sum + s.total, 0)
);
const totalValue = computed(() =>
  stages.value.reduce((sum, s) => sum + Number(s.value || 0), 0)
);

// Rótulo curto do canal, como na referência ("whatsapp", "email"...).
const channelOf = card => {
  const type = card.channel_type || '';
  const name = (card.inbox_name || '').toLowerCase();
  if (type.includes('Whatsapp') || name.includes('whatsapp')) return 'whatsapp';
  if (type.includes('Instagram') || name.includes('instagram'))
    return 'instagram';
  if (type.includes('Email')) return 'email';
  if (type.includes('FacebookPage')) return 'facebook';
  if (type.includes('Telegram')) return 'telegram';
  if (type.includes('WebWidget')) return 'site';
  if (type.includes('Sms') || type.includes('Twilio')) return 'sms';
  return name || 'api';
};

const timeAgo = unix => {
  const min = Math.max(0, Math.floor((Date.now() / 1000 - unix) / 60));
  if (min < 60) return `${min}m`;
  if (min < 1440) return `${Math.floor(min / 60)}h`;
  return `${Math.floor(min / 1440)}d`;
};

// Prazo: "Hoje", "Amanhã" ou "27 de jan."; vencido fica vermelho.
const dueInfo = dateStr => {
  if (!dateStr) return null;
  const [y, m, d] = dateStr.split('-').map(Number);
  const due = new Date(y, m - 1, d);
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const diff = Math.round((due - today) / 86400000);
  let label = due.toLocaleDateString('pt-BR', {
    day: 'numeric',
    month: 'short',
  });
  if (diff === 0) label = 'Hoje';
  if (diff === 1) label = 'Amanhã';
  let tone = 'text-n-slate-11';
  if (diff < 0) tone = 'text-n-ruby-11';
  else if (diff <= 1) tone = 'text-n-amber-11';
  return { label, tone, isDate: diff > 1 || diff < 0 };
};

const load = async () => {
  const params = Object.fromEntries(
    Object.entries(filters.value).filter(([, v]) => v)
  );
  try {
    const { data } = await KanbanAPI.board(params);
    stages.value = data.payload;
    error.value = '';
  } catch (e) {
    error.value = 'Não foi possível carregar o quadro.';
  } finally {
    loading.value = false;
  }
};

// vuedraggable emite {added|removed} por coluna; só o 'added' chama a API.
const onChange = async (stage, { added, removed }) => {
  if (removed) stage.total -= 1;
  if (!added) return;
  stage.total += 1;
  try {
    await KanbanAPI.move(added.element.id, stage.id);
  } finally {
    load(); // atualiza totais/valores (e desfaz a mudança se a API falhou)
  }
};

const openConversation = card =>
  router.push({
    name: 'inbox_conversation',
    params: { conversation_id: card.id },
  });

// --- Novo card ---
const openNewCard = (stageId = null) => {
  form.value = {
    name: '',
    phone_number: '',
    inbox_id: inboxes.value[0]?.id,
    stage_id: stageId || stages.value[0]?.id,
    deal_value: '',
    priority: '',
    kanban_due_on: '',
  };
  modal.value = 'card';
};
const saveNewCard = async () => {
  try {
    const { data } = await KanbanAPI.createCard(form.value);
    modal.value = null;
    await load();
    router.push({
      name: 'inbox_conversation',
      params: { conversation_id: data.id },
    });
  } catch (e) {
    form.value.error =
      'Não foi possível criar o card. Confira o telefone (com 55) e a caixa.';
  }
};

// --- Editar card ---
const openEdit = card => {
  form.value = {
    id: card.id,
    name: card.contact_name,
    deal_value: card.deal_value,
    priority: card.priority || '',
    kanban_due_on: card.due_on || '',
  };
  modal.value = 'edit';
};
const saveEdit = async () => {
  await KanbanAPI.updateCard(form.value.id, {
    deal_value: form.value.deal_value || null,
    priority: form.value.priority || null,
    kanban_due_on: form.value.kanban_due_on || null,
  });
  modal.value = null;
  load();
};

// --- Etapas ---
const saveStage = async (stage, attrs) => {
  Object.assign(stage, attrs);
  await kanbanStages.update(stage.id, { kanban_stage: attrs });
};
const addStage = async () => {
  await kanbanStages.create({
    kanban_stage: { name: 'Nova etapa', color: '#64748b' },
  });
  load();
};
const removeStage = async stage => {
  // eslint-disable-next-line no-alert
  const ok = window.confirm(
    `Apagar "${stage.name}"? As conversas voltam para a primeira etapa.`
  );
  if (!ok) return;
  await kanbanStages.delete(stage.id);
  load();
};
const moveStage = async (index, delta) => {
  const order = stages.value.map(s => s.id);
  if (!order[index + delta]) return;
  [order[index], order[index + delta]] = [order[index + delta], order[index]];
  await Promise.all(
    order.map((id, pos) =>
      kanbanStages.update(id, { kanban_stage: { position: pos } })
    )
  );
  load();
};

watch(filters, load, { deep: true });
onMounted(load);
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <!-- Barra superior -->
    <header
      class="flex flex-wrap items-center gap-2 px-5 py-3 border-b border-n-weak"
    >
      <div class="flex items-center gap-2 mr-auto">
        <span class="i-lucide-kanban size-4 text-n-slate-11" />
        <h1 class="text-base font-medium text-n-slate-12">
          Pipeline de Vendas
        </h1>
        <span
          class="px-1.5 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
        >
          {{ totalCards }}
        </span>
        <span v-if="totalValue" class="ml-2 text-xs text-n-slate-11">
          {{ money(totalValue) }}
        </span>
      </div>

      <label class="kanban-filter">
        <span class="i-lucide-user size-4 text-n-slate-11" />
        <select v-model="filters.assignee_id">
          <option value="">Todos os agentes</option>
          <option v-for="a in agents" :key="a.id" :value="a.id">
            {{ a.name }}
          </option>
        </select>
      </label>
      <label class="kanban-filter">
        <span class="i-lucide-inbox size-4 text-n-slate-11" />
        <select v-model="filters.inbox_id">
          <option value="">Todas as caixas</option>
          <option v-for="i in inboxes" :key="i.id" :value="i.id">
            {{ i.name }}
          </option>
        </select>
      </label>
      <button
        class="kanban-icon-btn"
        title="Etapas do funil"
        @click="modal = 'stages'"
      >
        <span class="i-lucide-settings size-4" />
      </button>
      <button
        class="flex items-center gap-1 h-8 px-3 text-sm font-medium text-white rounded-lg bg-n-brand hover:opacity-90"
        @click="openNewCard()"
      >
        <span class="i-lucide-plus size-4" />
        Adicionar card
      </button>
    </header>

    <div v-if="loading" class="p-6 text-sm text-n-slate-11">Carregando...</div>
    <div v-else-if="error" class="p-6 text-sm text-n-ruby-11">
      {{ error }}
      <button class="ml-2 underline" @click="load">Tentar de novo</button>
    </div>

    <!-- Colunas -->
    <div v-else class="flex flex-1 min-h-0 gap-3 p-4 overflow-x-auto">
      <section
        v-for="stage in stages"
        :key="stage.id"
        class="flex flex-col overflow-hidden border-2 w-80 shrink-0 rounded-xl"
        :style="{ borderColor: stage.color }"
      >
        <header
          class="flex items-center gap-2 px-3 py-2.5"
          :style="{ backgroundColor: stage.color }"
        >
          <span class="text-sm font-semibold text-white truncate">
            {{ stage.name }}
          </span>
          <span
            class="px-1.5 text-xs font-medium text-white rounded-md bg-black/20"
          >
            {{ stage.total }}
          </span>
          <span
            v-if="Number(stage.value)"
            class="text-xs font-medium text-white/80"
          >
            {{ money(stage.value) }}
          </span>
          <button
            class="ml-auto text-white/80 hover:text-white"
            title="Editar etapas"
            @click="modal = 'stages'"
          >
            <span class="i-lucide-settings size-4" />
          </button>
          <button
            class="text-white/80 hover:text-white"
            title="Adicionar card nesta etapa"
            @click="openNewCard(stage.id)"
          >
            <span class="i-lucide-plus size-4" />
          </button>
        </header>

        <Draggable
          v-model="stage.cards"
          group="kanban"
          item-key="id"
          ghost-class="opacity-40"
          class="flex flex-col flex-1 gap-2 p-2 overflow-y-auto bg-n-solid-1"
          @change="onChange(stage, $event)"
        >
          <template #item="{ element: card }">
            <article
              class="flex flex-col gap-2 p-3 border rounded-lg cursor-pointer bg-n-solid-2 border-n-weak hover:border-n-strong"
              @click="openConversation(card)"
            >
              <div class="flex items-start gap-2">
                <span
                  class="flex-1 text-sm font-medium truncate text-n-slate-12"
                >
                  {{ card.contact_name || `Conversa #${card.id}` }}
                </span>
                <span
                  v-if="card.unread"
                  class="px-1.5 text-[11px] font-semibold text-white rounded-full bg-n-brand"
                  :title="`${card.unread} mensagem(ns) não lida(s)`"
                >
                  {{ card.unread }}
                </span>
                <Avatar
                  v-if="card.assignee_name"
                  :name="card.assignee_name"
                  :src="card.assignee_thumbnail || ''"
                  :size="24"
                  rounded-full
                  :title="card.assignee_name"
                />
              </div>

              <Avatar
                :name="card.contact_name || '?'"
                :src="card.contact_thumbnail || ''"
                :size="28"
                :inbox="inboxById(card.inbox_id)"
                rounded-full
              />

              <div>
                <span
                  class="inline-flex items-center gap-1.5 px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
                >
                  <span
                    class="rounded-full size-1.5"
                    :class="CHANNEL_COLORS[channelOf(card)] || 'bg-n-slate-9'"
                  />
                  {{ channelOf(card) }}
                </span>
              </div>

              <div class="flex items-center gap-2 text-xs text-n-slate-11">
                <CardPriorityIcon :priority="card.priority || ''" />
                <span
                  v-if="Number(card.deal_value)"
                  class="font-medium text-n-slate-12"
                >
                  {{ money(card.deal_value) }}
                </span>
                <span class="flex-1" />
                <span
                  v-if="dueInfo(card.due_on)"
                  class="flex items-center gap-1"
                  :class="dueInfo(card.due_on).tone"
                >
                  <span
                    :class="
                      dueInfo(card.due_on).isDate
                        ? 'i-lucide-calendar'
                        : 'i-lucide-clock-alert'
                    "
                    class="size-3.5"
                  />
                  {{ dueInfo(card.due_on).label }}
                </span>
                <span class="flex items-center gap-1" title="Última atividade">
                  <span class="i-lucide-clock size-3.5" />
                  {{ timeAgo(card.last_activity_at) }}
                </span>
                <button
                  class="hover:text-n-slate-12"
                  title="Editar card"
                  @click.stop="openEdit(card)"
                >
                  <span class="i-lucide-pencil size-3.5" />
                </button>
              </div>
            </article>
          </template>
          <template #footer>
            <p
              v-if="!stage.cards.length"
              class="py-6 text-xs text-center text-n-slate-10"
            >
              Arraste cards para cá
            </p>
          </template>
        </Draggable>
      </section>
    </div>

    <!-- Modais -->
    <div
      v-if="modal"
      class="fixed inset-0 z-50 flex items-center justify-center bg-black/60"
      @click.self="modal = null"
    >
      <div
        class="flex flex-col w-full max-w-md gap-3 p-5 border shadow-xl rounded-xl bg-n-solid-2 border-n-weak text-n-slate-12"
      >
        <template v-if="modal === 'stages'">
          <h2 class="text-base font-semibold">Etapas do funil</h2>
          <div
            v-for="(s, i) in stages"
            :key="s.id"
            class="flex items-center gap-2"
          >
            <input
              type="color"
              :value="s.color"
              class="!mb-0 !h-8 !w-8 !p-0.5 rounded cursor-pointer"
              @change="saveStage(s, { color: $event.target.value })"
            />
            <input
              :value="s.name"
              class="!mb-0 flex-1"
              @change="saveStage(s, { name: $event.target.value })"
            />
            <button
              class="kanban-icon-btn"
              :disabled="i === 0"
              title="Subir"
              @click="moveStage(i, -1)"
            >
              <span class="i-lucide-arrow-up size-4" />
            </button>
            <button
              class="kanban-icon-btn"
              :disabled="i === stages.length - 1"
              title="Descer"
              @click="moveStage(i, 1)"
            >
              <span class="i-lucide-arrow-down size-4" />
            </button>
            <button
              class="kanban-icon-btn !text-n-ruby-11"
              title="Apagar"
              @click="removeStage(s)"
            >
              <span class="i-lucide-trash-2 size-4" />
            </button>
          </div>
          <div class="flex justify-between pt-2">
            <button class="text-sm text-n-brand" @click="addStage">
              + Adicionar etapa
            </button>
            <button class="kanban-btn-secondary" @click="modal = null">
              Fechar
            </button>
          </div>
        </template>

        <template v-if="modal === 'card' || modal === 'edit'">
          <h2 class="text-base font-semibold">
            {{ modal === 'card' ? 'Novo card' : form.name || 'Editar card' }}
          </h2>
          <template v-if="modal === 'card'">
            <input v-model="form.name" placeholder="Nome do contato" />
            <input
              v-model="form.phone_number"
              placeholder="Telefone com 55 e DDD (ex.: 5586999998888)"
            />
            <select v-model="form.inbox_id">
              <option v-for="i in inboxes" :key="i.id" :value="i.id">
                {{ i.name }}
              </option>
            </select>
            <select v-model="form.stage_id">
              <option v-for="s in stages" :key="s.id" :value="s.id">
                {{ s.name }}
              </option>
            </select>
          </template>
          <input
            v-model="form.deal_value"
            type="number"
            min="0"
            step="0.01"
            placeholder="Valor do negócio (R$)"
          />
          <select v-model="form.priority">
            <option value="">Sem prioridade</option>
            <option v-for="(label, key) in PRIORITIES" :key="key" :value="key">
              {{ label }}
            </option>
          </select>
          <label class="text-xs text-n-slate-11">
            Prazo
            <input v-model="form.kanban_due_on" type="date" />
          </label>
          <p v-if="form.error" class="text-sm text-n-ruby-11">
            {{ form.error }}
          </p>
          <div class="flex justify-end gap-2">
            <button class="kanban-btn-secondary" @click="modal = null">
              Cancelar
            </button>
            <button
              class="h-8 px-3 text-sm font-medium text-white rounded-lg bg-n-brand"
              @click="modal === 'card' ? saveNewCard() : saveEdit()"
            >
              {{ modal === 'card' ? 'Criar' : 'Salvar' }}
            </button>
          </div>
        </template>
      </div>
    </div>
  </div>
</template>

<style scoped>
.kanban-filter {
  @apply flex items-center gap-1.5 h-8 px-2 mb-0 rounded-lg border border-n-weak bg-n-solid-2;
}
.kanban-filter select {
  @apply mb-0 h-7 border-0 bg-transparent p-0 pr-6 text-sm text-n-slate-12;
}
.kanban-icon-btn {
  @apply flex items-center justify-center size-8 rounded-lg text-n-slate-11 hover:bg-n-alpha-2 disabled:opacity-30;
}
.kanban-btn-secondary {
  @apply px-3 h-8 text-sm rounded-lg bg-n-alpha-2 text-n-slate-12;
}
</style>

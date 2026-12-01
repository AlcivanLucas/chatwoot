<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useRouter } from 'vue-router';
import Draggable from 'vuedraggable';
import { useMapGetter } from 'dashboard/composables/store';
import KanbanAPI, { kanbanStages } from 'dashboard/api/kanban';

const router = useRouter();
const agents = useMapGetter('agents/getAgents');
const inboxes = useMapGetter('inboxes/getInboxes');

const stages = ref([]);
const loading = ref(true);
const filters = ref({ assignee_id: '', inbox_id: '' });
const modal = ref(null); // 'stages' | 'card' | 'edit'
const form = ref({});

const PRIORITIES = { low: 'Baixa', medium: 'Média', high: 'Alta', urgent: 'Urgente' };
const money = v =>
  Number(v || 0).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });

const load = async () => {
  const params = Object.fromEntries(
    Object.entries(filters.value).filter(([, v]) => v)
  );
  try {
    const { data } = await KanbanAPI.board(params);
    stages.value = data.payload;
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
const openNewCard = () => {
  form.value = {
    name: '',
    phone_number: '',
    inbox_id: inboxes.value[0]?.id,
    stage_id: stages.value[0]?.id,
    deal_value: '',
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
    // eslint-disable-next-line no-alert
    alert('Não foi possível criar o card. Verifique telefone e caixa de entrada.');
  }
};

// --- Editar valor / prioridade ---
const openEdit = card => {
  form.value = {
    id: card.id,
    deal_value: card.deal_value,
    priority: card.priority || '',
  };
  modal.value = 'edit';
};
const saveEdit = async () => {
  await KanbanAPI.updateCard(form.value.id, {
    deal_value: form.value.deal_value || null,
    priority: form.value.priority || null,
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
  if (!confirm(`Apagar "${stage.name}"? As conversas voltam para a primeira etapa.`))
    return;
  await kanbanStages.delete(stage.id);
  load();
};
const moveStage = async (index, delta) => {
  const list = stages.value;
  const other = list[index + delta];
  if (!other) return;
  // renumera 0..n com a troca para não depender de posições antigas repetidas
  const order = list.map(s => s.id);
  [order[index], order[index + delta]] = [order[index + delta], order[index]];
  await Promise.all(
    order.map((id, pos) =>
      kanbanStages.update(id, { kanban_stage: { position: pos } })
    )
  );
  load();
};

const hasFilters = computed(() => Object.values(filters.value).some(Boolean));
watch(filters, load, { deep: true });
onMounted(load);
</script>

<template>
  <div class="flex flex-col w-full h-full bg-n-surface-1">
    <header class="flex flex-wrap items-center gap-3 px-6 py-4">
      <h1 class="mr-auto text-lg font-medium text-n-slate-12">Kanban</h1>
      <select v-model="filters.assignee_id" class="!mb-0 !w-auto">
        <option value="">Todos os agentes</option>
        <option v-for="a in agents" :key="a.id" :value="a.id">
          {{ a.name }}
        </option>
      </select>
      <select v-model="filters.inbox_id" class="!mb-0 !w-auto">
        <option value="">Todas as caixas</option>
        <option v-for="i in inboxes" :key="i.id" :value="i.id">
          {{ i.name }}
        </option>
      </select>
      <button class="px-3 py-1.5 text-sm rounded-lg bg-n-alpha-2 text-n-slate-12" @click="modal = 'stages'">
        Etapas
      </button>
      <button class="px-3 py-1.5 text-sm text-white rounded-lg bg-n-brand" @click="openNewCard">
        + Novo card
      </button>
    </header>

    <div v-if="loading" class="px-6 text-n-slate-11">Carregando...</div>
    <div v-else class="flex flex-1 gap-3 px-6 pb-4 overflow-x-auto">
      <section
        v-for="stage in stages"
        :key="stage.id"
        class="flex flex-col w-72 shrink-0 rounded-lg bg-n-alpha-1"
      >
        <h3
          class="px-3 py-2 text-sm font-medium text-white rounded-t-lg"
          :style="{ backgroundColor: stage.color }"
        >
          <div class="flex items-center justify-between">
            <span>{{ stage.name }}</span>
            <span class="opacity-80">{{ stage.total }}</span>
          </div>
          <div v-if="Number(stage.value)" class="text-xs opacity-80">
            {{ money(stage.value) }}
          </div>
        </h3>
        <Draggable
          v-model="stage.cards"
          group="kanban"
          item-key="id"
          class="flex flex-col flex-1 gap-2 p-2 overflow-y-auto min-h-24"
          @change="onChange(stage, $event)"
        >
          <template #item="{ element: card }">
            <article
              class="p-3 rounded-lg shadow-sm cursor-pointer bg-n-surface-2 hover:bg-n-alpha-2"
              @click="openConversation(card)"
            >
              <div class="flex items-center gap-2">
                <img v-if="card.contact_thumbnail" :src="card.contact_thumbnail" class="rounded-full size-6" />
                <span class="flex-1 text-sm font-medium truncate text-n-slate-12">
                  {{ card.contact_name || `#${card.id}` }}
                </span>
                <span
                  v-if="card.unread"
                  class="px-1.5 text-xs text-white rounded-full bg-n-brand"
                  :title="`${card.unread} não lida(s)`"
                >
                  {{ card.unread }}
                </span>
              </div>
              <div class="mt-1 text-xs text-n-slate-11">
                {{ card.inbox_name }}
                <span v-if="card.assignee_name">· {{ card.assignee_name }}</span>
              </div>
              <div class="flex items-center gap-2 mt-2 text-xs">
                <span v-if="card.priority" class="px-1.5 rounded bg-n-alpha-3 text-n-slate-12">
                  {{ PRIORITIES[card.priority] }}
                </span>
                <span v-if="Number(card.deal_value)" class="font-medium text-n-slate-12">
                  {{ money(card.deal_value) }}
                </span>
                <button class="ml-auto text-n-slate-11 hover:text-n-slate-12" title="Valor e prioridade" @click.stop="openEdit(card)">
                  ✎
                </button>
              </div>
            </article>
          </template>
        </Draggable>
      </section>
    </div>
    <p v-if="hasFilters" class="px-6 pb-2 text-xs text-n-slate-11">
      Filtros ativos.
    </p>

    <!-- Modais -->
    <div v-if="modal" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40" @click.self="modal = null">
      <div class="w-full max-w-md p-5 space-y-3 rounded-xl bg-n-surface-1 text-n-slate-12">
        <template v-if="modal === 'stages'">
          <h2 class="text-base font-medium">Etapas do funil</h2>
          <div v-for="(s, i) in stages" :key="s.id" class="flex items-center gap-2">
            <input type="color" :value="s.color" class="!mb-0 !w-9 !p-0" @change="saveStage(s, { color: $event.target.value })" />
            <input :value="s.name" class="!mb-0" @change="saveStage(s, { name: $event.target.value })" />
            <button :disabled="i === 0" @click="moveStage(i, -1)">↑</button>
            <button :disabled="i === stages.length - 1" @click="moveStage(i, 1)">↓</button>
            <button class="text-red-500" @click="removeStage(s)">✕</button>
          </div>
          <button class="text-sm text-n-brand" @click="addStage">+ Adicionar etapa</button>
        </template>

        <template v-if="modal === 'card'">
          <h2 class="text-base font-medium">Novo card</h2>
          <input v-model="form.name" placeholder="Nome do contato" />
          <input v-model="form.phone_number" placeholder="Telefone com DDD (ex.: 86999998888)" />
          <select v-model="form.inbox_id">
            <option v-for="i in inboxes" :key="i.id" :value="i.id">{{ i.name }}</option>
          </select>
          <select v-model="form.stage_id">
            <option v-for="s in stages" :key="s.id" :value="s.id">{{ s.name }}</option>
          </select>
          <input v-model="form.deal_value" type="number" min="0" step="0.01" placeholder="Valor do negócio (opcional)" />
          <button class="px-3 py-1.5 text-sm text-white rounded-lg bg-n-brand" @click="saveNewCard">Criar</button>
        </template>

        <template v-if="modal === 'edit'">
          <h2 class="text-base font-medium">Valor e prioridade</h2>
          <input v-model="form.deal_value" type="number" min="0" step="0.01" placeholder="Valor do negócio" />
          <select v-model="form.priority">
            <option value="">Sem prioridade</option>
            <option v-for="(label, key) in PRIORITIES" :key="key" :value="key">{{ label }}</option>
          </select>
          <button class="px-3 py-1.5 text-sm text-white rounded-lg bg-n-brand" @click="saveEdit">Salvar</button>
        </template>
      </div>
    </div>
  </div>
</template>

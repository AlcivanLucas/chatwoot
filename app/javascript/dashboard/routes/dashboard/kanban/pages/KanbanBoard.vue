<script setup>
import { ref, computed, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import Draggable from 'vuedraggable';
import { useDebounceFn } from '@vueuse/core';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import LeadCard from '../components/LeadCard.vue';
import LeadModal from '../components/LeadModal.vue';
import StagesManager from '../components/StagesManager.vue';
import PipelineInboxes from '../components/PipelineInboxes.vue';
import { kanbanPipelinesAPI, leadsAPI, apiError } from 'dashboard/api/kanban';
import { money } from '../helpers';

const { t } = useI18n();
const route = useRoute();
const store = useStore();
const { isAdmin } = useAdmin();
const agents = useMapGetter('agents/getAgents');
const inboxes = useMapGetter('inboxes/getInboxes');
const labels = useMapGetter('labels/getLabels');

const pipelineId = computed(() => route.params.pipelineId);
const pipeline = ref(null);
const stages = ref([]);
const loading = ref(true);
const error = ref('');
const search = ref('');
const filters = ref({ assignee_id: '', inbox_id: '', label: '' });
const leadModal = ref(null);
const stagesManager = ref(null);
const pipelineInboxes = ref(null);

const agentOptions = computed(() => [
  { value: '', label: t('KANBAN.FILTER_ALL_AGENTS') },
  ...agents.value.map(a => ({ value: a.id, label: a.name })),
]);
const inboxOptions = computed(() => [
  { value: '', label: t('KANBAN.FILTER_ALL_INBOXES') },
  ...inboxes.value.map(i => ({ value: i.id, label: i.name })),
]);
const labelOptions = computed(() => [
  { value: '', label: t('KANBAN.FILTER_ALL_LABELS') },
  ...labels.value.map(l => ({ value: l.title, label: l.title })),
]);

const totalLeads = computed(() =>
  stages.value.reduce((sum, s) => sum + Number(s.total ?? s.leads.length), 0)
);
const totalValue = computed(() =>
  stages.value.reduce((sum, s) => sum + Number(s.value || 0), 0)
);

// Descarta respostas antigas ao trocar de funil/filtro rapidamente.
let requestSeq = 0;
const load = async () => {
  requestSeq += 1;
  const seq = requestSeq;
  const params = Object.fromEntries(
    Object.entries({ ...filters.value, q: search.value.trim() }).filter(
      ([, v]) => v
    )
  );
  try {
    const { data } = await kanbanPipelinesAPI.board(pipelineId.value, params);
    if (seq !== requestSeq) return;
    pipeline.value = data.pipeline;
    stages.value = data.stages || [];
    error.value = '';
  } catch (e) {
    if (seq !== requestSeq) return;
    error.value = apiError(e, t('KANBAN.LOAD_ERROR'));
  } finally {
    if (seq === requestSeq) loading.value = false;
  }
};
const loadDebounced = useDebounceFn(load, 300);

// vuedraggable: 'added' (veio de outra etapa) ou 'moved' (mesma etapa).
// ponytail: com filtro ativo o índice é o da lista filtrada; a posição exata
// só é garantida sem filtros.
const onChange = async (stage, { added, moved }) => {
  const change = added || moved;
  if (!change) return;
  try {
    await leadsAPI.move(change.element.id, stage.id, change.newIndex);
  } catch (e) {
    useAlert(apiError(e, t('KANBAN.MOVE_ERROR')));
  }
  load(); // totais atualizados (e desfaz a mudança se a API falhou)
};

const newLead = stage =>
  leadModal.value.open(null, {
    pipeline_id: Number(pipelineId.value),
    stage_id: stage?.id,
  });

const onStagesChanged = () => {
  load();
  store.dispatch('kanbanPipelines/get');
};
const onLeadSaved = () => {
  load();
  store.dispatch('kanbanPipelines/get');
};

watch(
  pipelineId,
  id => {
    if (!id) return;
    loading.value = true;
    stages.value = [];
    pipeline.value = null;
    load();
  },
  { immediate: true }
);
watch(filters, load, { deep: true });
watch(search, loadDebounced);

if (!agents.value.length) store.dispatch('agents/get');
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <header
      class="flex flex-wrap items-center gap-2 px-5 py-3 border-b border-n-weak"
    >
      <div class="flex flex-col mr-auto min-w-0">
        <h1 class="text-base font-medium truncate text-n-slate-12">
          {{ pipeline?.name || t('SIDEBAR.KANBAN') }}
        </h1>
        <span class="text-xs text-n-slate-11">
          {{
            t('KANBAN.LEADS_TOTAL', {
              count: totalLeads,
              value: money(totalValue),
            })
          }}
        </span>
      </div>
      <Input
        v-model="search"
        size="sm"
        type="search"
        :placeholder="t('KANBAN.SEARCH_PLACEHOLDER')"
        class="w-48"
      />
      <Select
        v-model="filters.assignee_id"
        :options="agentOptions"
        :aria-label="t('KANBAN.FILTER_ALL_AGENTS')"
      />
      <Select
        v-model="filters.inbox_id"
        :options="inboxOptions"
        :aria-label="t('KANBAN.FILTER_ALL_INBOXES')"
      />
      <Select
        v-model="filters.label"
        :options="labelOptions"
        :aria-label="t('KANBAN.FILTER_ALL_LABELS')"
      />
      <Button
        v-if="isAdmin && pipeline"
        variant="ghost"
        color="slate"
        icon="i-lucide-inbox"
        :title="t('KANBAN.INBOXES.OPEN')"
        :aria-label="t('KANBAN.INBOXES.OPEN')"
        @click="pipelineInboxes.open()"
      />
      <Button
        v-if="isAdmin && pipeline"
        variant="ghost"
        color="slate"
        icon="i-lucide-settings"
        :title="t('KANBAN.MANAGE_STAGES')"
        :aria-label="t('KANBAN.MANAGE_STAGES')"
        @click="stagesManager.open()"
      />
      <Button
        icon="i-lucide-plus"
        :label="t('KANBAN.NEW_LEAD')"
        :disabled="!stages.length"
        @click="newLead(stages[0])"
      />
    </header>

    <div v-if="loading" class="p-6 text-sm text-n-slate-11">
      {{ t('KANBAN.LOADING') }}
    </div>
    <div v-else-if="error" class="p-6 text-sm text-n-ruby-11">
      {{ error }}
      <button class="ml-2 underline" @click="load">
        {{ t('KANBAN.RETRY') }}
      </button>
    </div>

    <div v-else class="flex flex-1 min-h-0 gap-3 p-4 overflow-x-auto">
      <section
        v-for="stage in stages"
        :key="stage.id"
        class="flex flex-col min-h-0 rounded-lg w-72 shrink-0 bg-n-alpha-1"
      >
        <header class="px-3 pt-3 pb-2">
          <div class="flex items-center gap-1.5">
            <h2
              class="flex-1 mb-0 text-xs font-semibold tracking-wide uppercase truncate text-n-slate-12"
              :title="stage.name"
            >
              {{ stage.name }}
            </h2>
            <span
              v-if="stage.qualification"
              class="i-lucide-user-search size-3.5 text-n-blue-11"
              :title="t('KANBAN.STAGES.QUALIFICATION_HINT')"
            />
            <span
              v-if="stage.on_enter_actions?.length"
              class="i-lucide-zap size-3.5 text-n-amber-11"
              :title="
                t('KANBAN.AUTOMATIONS.ACTIVE', {
                  count: stage.on_enter_actions.length,
                })
              "
            />
            <span
              v-if="stage.kind === 'won'"
              class="i-lucide-trophy size-3.5 text-n-teal-11"
              :title="t('KANBAN.STAGES.KINDS.WON')"
            />
            <span
              v-else-if="stage.kind === 'lost'"
              class="i-lucide-circle-x size-3.5 text-n-ruby-11"
              :title="t('KANBAN.STAGES.KINDS.LOST')"
            />
            <button
              type="button"
              class="flex items-center justify-center rounded size-6 text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
              :title="t('KANBAN.ADD_LEAD_HERE')"
              :aria-label="t('KANBAN.ADD_LEAD_HERE')"
              @click="newLead(stage)"
            >
              <span class="i-lucide-plus size-4" />
            </button>
          </div>
          <div
            class="h-0.5 mt-2 rounded-full"
            :style="{ backgroundColor: stage.color }"
          />
          <p class="mt-1.5 mb-0 text-xs text-n-slate-11">
            {{
              t('KANBAN.LEADS_TOTAL', {
                count: stage.total ?? stage.leads.length,
                value: money(stage.value),
              })
            }}
          </p>
        </header>

        <Draggable
          v-model="stage.leads"
          group="leads"
          item-key="id"
          :animation="150"
          ghost-class="opacity-40"
          class="flex flex-col flex-1 gap-2 px-2 pb-2 overflow-y-auto min-h-[4rem]"
          @change="onChange(stage, $event)"
        >
          <template #item="{ element }">
            <LeadCard :lead="element" @edit="leadModal.open($event)" />
          </template>
          <template #footer>
            <p
              v-if="!stage.leads.length"
              class="py-6 mb-0 text-xs text-center text-n-slate-10"
            >
              {{ t('KANBAN.EMPTY_STAGE') }}
            </p>
          </template>
        </Draggable>
      </section>
    </div>

    <LeadModal ref="leadModal" @saved="onLeadSaved" @deleted="onLeadSaved" />
    <PipelineInboxes
      v-if="pipeline"
      ref="pipelineInboxes"
      :pipeline-id="pipeline.id"
      :stages="stages"
    />
    <StagesManager
      v-if="pipeline"
      ref="stagesManager"
      :pipeline-id="pipeline.id"
      :stages="stages"
      @changed="onStagesChanged"
    />
  </div>
</template>

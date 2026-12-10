<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { kanbanPipelinesAPI, apiError } from 'dashboard/api/kanban';

// Canais que alimentam o funil (D60): cada caixa de entrada vai para um único
// funil, numa etapa de entrada. Marcar aqui uma caixa de outro funil move ela.
const props = defineProps({
  pipelineId: { type: [Number, String], required: true },
  stages: { type: Array, default: () => [] },
});
const emit = defineEmits(['saved']);

const { t } = useI18n();
const store = useStore();
const inboxes = useMapGetter('inboxes/getInboxes');
const pipelines = useMapGetter('kanbanPipelines/getPipelines');

const dialogRef = ref(null);
const selection = ref({});
const error = ref('');
const saving = ref(false);

const stageOptions = computed(() =>
  props.stages
    .filter(stage => stage.kind === 'open')
    .map(stage => ({ value: stage.id, label: stage.name }))
);

// inbox_id -> funil em que a caixa está hoje.
const routedPipeline = computed(() => {
  const map = {};
  pipelines.value.forEach(pipeline => {
    (pipeline.inbox_routes || []).forEach(route => {
      map[route.inbox_id] = pipeline;
    });
  });
  return map;
});

const otherPipelineName = inbox => {
  const pipeline = routedPipeline.value[inbox.id];
  return pipeline && pipeline.id !== Number(props.pipelineId)
    ? pipeline.name
    : '';
};

const open = () => {
  const current = pipelines.value.find(p => p.id === Number(props.pipelineId));
  const stageByInbox = Object.fromEntries(
    (current?.inbox_routes || []).map(r => [r.inbox_id, r.stage_id])
  );
  selection.value = Object.fromEntries(
    inboxes.value.map(inbox => [
      inbox.id,
      {
        enabled: Boolean(stageByInbox[inbox.id]),
        stageId: stageByInbox[inbox.id] || stageOptions.value[0]?.value,
      },
    ])
  );
  error.value = '';
  dialogRef.value.open();
};

const save = async () => {
  const routes = Object.entries(selection.value)
    .filter(([, choice]) => choice.enabled)
    .map(([inboxId, choice]) => ({
      inbox_id: Number(inboxId),
      stage_id: choice.stageId,
    }));
  saving.value = true;
  try {
    await kanbanPipelinesAPI.updateInboxRoutes(props.pipelineId, routes);
    await store.dispatch('kanbanPipelines/get');
    emit('saved');
    dialogRef.value.close();
  } catch (e) {
    error.value = apiError(e, t('KANBAN.INBOXES.ERROR'));
  } finally {
    saving.value = false;
  }
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="2xl"
    position="top"
    overflow-y-auto
    :title="t('KANBAN.INBOXES.TITLE')"
    :description="t('KANBAN.INBOXES.DESCRIPTION')"
    :confirm-button-label="t('KANBAN.SAVE')"
    :is-loading="saving"
    @confirm="save"
  >
    <div class="flex flex-col gap-2">
      <p v-if="!inboxes.length" class="mb-0 text-sm text-n-slate-11">
        {{ t('KANBAN.INBOXES.EMPTY') }}
      </p>
      <div
        v-for="inbox in inboxes"
        :key="inbox.id"
        class="grid items-center grid-cols-[1.5rem_1fr] sm:grid-cols-[1.5rem_1fr_12rem] gap-2"
      >
        <Checkbox
          v-model="selection[inbox.id].enabled"
          :aria-label="inbox.name"
        />
        <div class="flex flex-col min-w-0">
          <span class="text-sm truncate text-n-slate-12">{{ inbox.name }}</span>
          <span v-if="otherPipelineName(inbox)" class="text-xs text-n-amber-11">
            {{
              t('KANBAN.INBOXES.IN_OTHER', { name: otherPipelineName(inbox) })
            }}
          </span>
        </div>
        <Select
          v-model="selection[inbox.id].stageId"
          :options="stageOptions"
          :disabled="!selection[inbox.id].enabled"
          :aria-label="t('KANBAN.INBOXES.ENTRY_STAGE')"
          class="col-start-2 sm:col-start-auto !w-full [&_select]:w-full"
        />
      </div>
      <p class="mt-2 mb-0 text-xs text-n-slate-11">
        {{ t('KANBAN.INBOXES.FALLBACK') }}
      </p>
      <p v-if="error" class="mb-0 text-sm text-n-ruby-11">{{ error }}</p>
    </div>
  </Dialog>
</template>

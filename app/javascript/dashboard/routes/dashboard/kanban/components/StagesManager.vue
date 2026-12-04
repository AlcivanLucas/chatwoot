<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import StageAutomations from './StageAutomations.vue';
import { kanbanPipelinesAPI, apiError } from 'dashboard/api/kanban';

// Gerencia as etapas de um funil. Cada alteração vai direto para a API e
// emite 'changed' para o quadro recarregar.
const props = defineProps({
  pipelineId: { type: [Number, String], required: true },
  stages: { type: Array, default: () => [] },
});
const emit = defineEmits(['changed']);

const { t } = useI18n();
const dialogRef = ref(null);
const automationsRef = ref(null);
const error = ref('');
const busy = ref(false);

const kindOptions = computed(() => [
  { value: 'open', label: t('KANBAN.STAGES.KINDS.OPEN') },
  { value: 'won', label: t('KANBAN.STAGES.KINDS.WON') },
  { value: 'lost', label: t('KANBAN.STAGES.KINDS.LOST') },
]);

const run = async request => {
  error.value = '';
  busy.value = true;
  try {
    await request();
    emit('changed');
  } catch (e) {
    error.value = apiError(e, t('KANBAN.STAGES.ERROR'));
  } finally {
    busy.value = false;
  }
};

const api = kanbanPipelinesAPI;
const update = (stage, attrs) =>
  run(() => api.updateStage(props.pipelineId, stage.id, attrs));

const rename = (stage, event) => {
  const name = event.target.value.trim();
  if (name && name !== stage.name) update(stage, { name });
};

const add = () =>
  run(() =>
    api.createStage(props.pipelineId, {
      name: t('KANBAN.STAGES.NEW_STAGE_NAME'),
      color: '#64748b',
      kind: 'open',
    })
  );

const remove = stage => {
  // eslint-disable-next-line no-alert
  if (!window.confirm(t('KANBAN.STAGES.DELETE_CONFIRM', { name: stage.name })))
    return;
  run(() => api.deleteStage(props.pipelineId, stage.id));
};

const move = (index, delta) => {
  const ids = props.stages.map(s => s.id);
  [ids[index], ids[index + delta]] = [ids[index + delta], ids[index]];
  run(() => api.reorderStages(props.pipelineId, ids));
};

defineExpose({ open: () => dialogRef.value.open() });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="2xl"
    position="top"
    overflow-y-auto
    :title="t('KANBAN.STAGES.TITLE')"
    :show-confirm-button="false"
    :cancel-button-label="t('KANBAN.STAGES.CLOSE')"
  >
    <div class="flex flex-col gap-2" :class="{ 'opacity-60': busy }">
      <div
        class="hidden sm:grid grid-cols-[2rem_1fr_9rem_3.5rem_8rem] gap-2 text-xs text-n-slate-11"
      >
        <span>{{ t('KANBAN.STAGES.COLOR') }}</span>
        <span>{{ t('KANBAN.STAGES.NAME') }}</span>
        <span>{{ t('KANBAN.STAGES.KIND') }}</span>
        <span :title="t('KANBAN.STAGES.QUALIFICATION_HINT')">
          {{ t('KANBAN.STAGES.QUALIFICATION') }}
        </span>
      </div>
      <div
        v-for="(stage, index) in stages"
        :key="stage.id"
        class="grid grid-cols-[2rem_1fr] sm:grid-cols-[2rem_1fr_9rem_3.5rem_8rem] items-center gap-2"
      >
        <input
          type="color"
          :value="stage.color"
          :aria-label="t('KANBAN.STAGES.COLOR')"
          class="!mb-0 !h-8 !w-8 !p-0.5 rounded cursor-pointer"
          @change="update(stage, { color: $event.target.value })"
        />
        <Input
          :model-value="stage.name"
          size="sm"
          :aria-label="t('KANBAN.STAGES.NAME')"
          @blur="rename(stage, $event)"
          @enter="rename(stage, $event)"
        />
        <Select
          :model-value="stage.kind || 'open'"
          :options="kindOptions"
          :aria-label="t('KANBAN.STAGES.KIND')"
          class="col-start-2 sm:col-start-auto !w-full [&_select]:w-full"
          @update:model-value="update(stage, { kind: $event })"
        />
        <label
          class="flex items-center col-start-2 gap-2 mb-0 text-xs sm:col-start-auto sm:justify-center text-n-slate-11"
          :title="t('KANBAN.STAGES.QUALIFICATION_HINT')"
        >
          <Checkbox
            :model-value="stage.qualification"
            :disabled="busy || stage.kind !== 'open'"
            @update:model-value="update(stage, { qualification: $event })"
          />
          <span class="sm:hidden">{{ t('KANBAN.STAGES.QUALIFICATION') }}</span>
        </label>
        <div class="flex items-center col-start-2 gap-1 sm:col-start-auto">
          <Button
            type="button"
            variant="ghost"
            :color="stage.on_enter_actions?.length ? 'amber' : 'slate'"
            size="sm"
            icon="i-lucide-zap"
            :label="
              stage.on_enter_actions?.length
                ? String(stage.on_enter_actions.length)
                : ''
            "
            :title="t('KANBAN.AUTOMATIONS.OPEN')"
            :disabled="busy"
            @click="automationsRef.open(pipelineId, stage)"
          />
          <Button
            type="button"
            variant="ghost"
            color="slate"
            size="sm"
            icon="i-lucide-arrow-up"
            :title="t('KANBAN.STAGES.MOVE_UP')"
            :disabled="index === 0 || busy"
            @click="move(index, -1)"
          />
          <Button
            type="button"
            variant="ghost"
            color="slate"
            size="sm"
            icon="i-lucide-arrow-down"
            :title="t('KANBAN.STAGES.MOVE_DOWN')"
            :disabled="index === stages.length - 1 || busy"
            @click="move(index, 1)"
          />
          <Button
            type="button"
            variant="ghost"
            color="ruby"
            size="sm"
            icon="i-lucide-trash-2"
            :title="t('KANBAN.DELETE')"
            :disabled="stages.length === 1 || busy"
            @click="remove(stage)"
          />
        </div>
      </div>
      <p v-if="error" class="mb-0 text-sm text-n-ruby-11">{{ error }}</p>
      <div>
        <Button
          type="button"
          variant="link"
          size="sm"
          icon="i-lucide-plus"
          :label="t('KANBAN.STAGES.ADD')"
          :disabled="busy"
          @click="add"
        />
      </div>
    </div>
    <StageAutomations ref="automationsRef" @saved="emit('changed')" />
  </Dialog>
</template>

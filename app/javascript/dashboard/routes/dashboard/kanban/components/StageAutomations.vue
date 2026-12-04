<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { kanbanPipelinesAPI, apiError } from 'dashboard/api/kanban';
import { STAGE_ACTIONS } from '../constants';

// Automações "ao entrar nesta etapa" (D65). Uso: modalRef.open(pipelineId, stage).
const emit = defineEmits(['saved']);

const { t } = useI18n();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const teams = useMapGetter('teams/getTeams');
const labels = useMapGetter('labels/getLabels');

const dialogRef = ref(null);
const pipelineId = ref(null);
const stage = ref(null);
const actions = ref([]);
const error = ref('');
const saving = ref(false);

const MESSAGE_MAX_LENGTH = 1000;

const actionOptions = computed(() =>
  STAGE_ACTIONS.map(action => ({
    value: action.name,
    label: t(`KANBAN.AUTOMATIONS.ACTIONS.${action.name.toUpperCase()}`),
  }))
);

const choiceOptions = computed(() => ({
  agent: agents.value.map(a => ({ value: a.id, label: a.name })),
  team: teams.value.map(team => ({ value: team.id, label: team.name })),
  label: labels.value.map(l => ({ value: l.title, label: l.title })),
}));

const paramType = action =>
  STAGE_ACTIONS.find(a => a.name === action.action_name)?.param;

const optionsFor = action => [
  { value: '', label: t('KANBAN.AUTOMATIONS.SELECT') },
  ...(choiceOptions.value[paramType(action)] || []),
];

const open = (targetPipelineId, targetStage) => {
  if (!agents.value.length) store.dispatch('agents/get');
  if (!teams.value.length) store.dispatch('teams/get');
  pipelineId.value = targetPipelineId;
  stage.value = targetStage;
  // Cada ação tem um parâmetro; o formulário edita action_params[0].
  actions.value = (targetStage.on_enter_actions || []).map(action => ({
    action_name: action.action_name,
    value: action.action_params?.[0] ?? '',
  }));
  error.value = '';
  dialogRef.value.open();
};

const add = () =>
  actions.value.push({ action_name: STAGE_ACTIONS[0].name, value: '' });

const remove = index => actions.value.splice(index, 1);

// Trocar o tipo da ação limpa o parâmetro, que não serve mais.
const changeType = (action, name) => {
  action.action_name = name;
  action.value = '';
};

const save = async () => {
  if (actions.value.some(action => String(action.value).trim() === '')) {
    error.value = t('KANBAN.AUTOMATIONS.REQUIRED');
    return;
  }
  const onEnterActions = actions.value.map(action => ({
    action_name: action.action_name,
    action_params: [action.value],
  }));
  saving.value = true;
  try {
    await kanbanPipelinesAPI.updateStage(pipelineId.value, stage.value.id, {
      on_enter_actions: onEnterActions,
    });
    emit('saved');
    dialogRef.value.close();
  } catch (e) {
    error.value = apiError(e, t('KANBAN.AUTOMATIONS.ERROR'));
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
    :title="t('KANBAN.AUTOMATIONS.TITLE', { stage: stage?.name || '' })"
    :description="t('KANBAN.AUTOMATIONS.DESCRIPTION')"
    :confirm-button-label="t('KANBAN.SAVE')"
    :is-loading="saving"
    @confirm="save"
  >
    <div class="flex flex-col gap-3">
      <p
        v-if="!actions.length"
        class="py-4 mb-0 text-sm text-center text-n-slate-11"
      >
        {{ t('KANBAN.AUTOMATIONS.EMPTY') }}
      </p>
      <div
        v-for="(action, index) in actions"
        :key="index"
        class="flex flex-col gap-2 p-3 rounded-lg bg-n-alpha-1"
      >
        <div class="flex items-center gap-2">
          <Select
            :model-value="action.action_name"
            :options="actionOptions"
            :aria-label="t('KANBAN.AUTOMATIONS.ACTION')"
            class="flex-1 [&_select]:w-full"
            @update:model-value="changeType(action, $event)"
          />
          <Button
            type="button"
            variant="ghost"
            color="ruby"
            size="sm"
            icon="i-lucide-trash-2"
            :title="t('KANBAN.DELETE')"
            @click="remove(index)"
          />
        </div>
        <TextArea
          v-if="paramType(action) === 'text'"
          v-model="action.value"
          :max-length="MESSAGE_MAX_LENGTH"
          :placeholder="t('KANBAN.AUTOMATIONS.MESSAGE_PLACEHOLDER')"
          auto-height
        />
        <Input
          v-else-if="paramType(action) === 'days'"
          v-model="action.value"
          type="number"
          min="0"
          :placeholder="t('KANBAN.AUTOMATIONS.DAYS_PLACEHOLDER')"
        />
        <Input
          v-else-if="paramType(action) === 'url'"
          v-model="action.value"
          type="url"
          placeholder="https://"
        />
        <Select
          v-else
          v-model="action.value"
          :options="optionsFor(action)"
          class="!w-full [&_select]:w-full"
        />
        <p
          v-if="action.action_name === 'round_robin_team'"
          class="mb-0 text-xs text-n-slate-11"
        >
          {{ t('KANBAN.AUTOMATIONS.ROUND_ROBIN_HINT') }}
        </p>
      </div>
      <p v-if="error" class="mb-0 text-sm text-n-ruby-11">{{ error }}</p>
      <div>
        <Button
          type="button"
          variant="link"
          size="sm"
          icon="i-lucide-plus"
          :label="t('KANBAN.AUTOMATIONS.ADD')"
          @click="add"
        />
      </div>
    </div>
  </Dialog>
</template>

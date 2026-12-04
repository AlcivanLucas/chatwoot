<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import ContactPicker from './ContactPicker.vue';
import { leadsAPI, apiError } from 'dashboard/api/kanban';

// Modal de criar/editar lead. Uso: modalRef.open(lead) ou
// modalRef.open(null, { pipeline_id, stage_id, contact, conversation_id }).
const emit = defineEmits(['saved', 'deleted']);

const { t } = useI18n();
const store = useStore();
const pipelines = useMapGetter('kanbanPipelines/getPipelines');
const agents = useMapGetter('agents/getAgents');
const labels = useMapGetter('labels/getLabels');

const dialogRef = ref(null);
const lead = ref(null);
const initialContact = ref(null);
const form = ref({});
const error = ref('');
const saving = ref(false);

const stagesOf = pipelineId =>
  [
    ...(pipelines.value.find(p => p.id === Number(pipelineId))?.stages || []),
  ].sort((a, b) => a.position - b.position);

const pipelineOptions = computed(() =>
  pipelines.value.map(p => ({ value: p.id, label: p.name }))
);
const stageOptions = computed(() =>
  stagesOf(form.value.pipeline_id).map(s => ({ value: s.id, label: s.name }))
);
const agentOptions = computed(() => [
  { value: '', label: t('KANBAN.LEAD_MODAL.NO_ASSIGNEE') },
  ...agents.value.map(a => ({ value: a.id, label: a.name })),
]);
const priorityOptions = computed(() => [
  { value: '', label: t('KANBAN.LEAD_MODAL.NO_PRIORITY') },
  { value: 'urgent', label: t('CONVERSATION.PRIORITY.OPTIONS.URGENT') },
  { value: 'high', label: t('CONVERSATION.PRIORITY.OPTIONS.HIGH') },
  { value: 'medium', label: t('CONVERSATION.PRIORITY.OPTIONS.MEDIUM') },
  { value: 'low', label: t('CONVERSATION.PRIORITY.OPTIONS.LOW') },
]);
const labelOptions = computed(() =>
  labels.value.map(l => ({ value: l.title, label: l.title }))
);

// Trocou de funil: cai na primeira etapa dele.
watch(
  () => form.value.pipeline_id,
  pipelineId => {
    const stages = stagesOf(pipelineId);
    if (!stages.some(s => s.id === form.value.stage_id)) {
      form.value.stage_id = stages[0]?.id || '';
    }
  }
);

const open = (existing = null, defaults = {}) => {
  if (!agents.value.length) store.dispatch('agents/get');
  if (!pipelines.value.length) store.dispatch('kanbanPipelines/get');

  const pipelineId =
    existing?.pipeline_id ?? defaults.pipeline_id ?? pipelines.value[0]?.id;
  lead.value = existing;
  initialContact.value = existing?.contact ?? defaults.contact ?? null;
  form.value = {
    title: existing?.title ?? defaults.title ?? '',
    contact_id: initialContact.value?.id ?? null,
    pipeline_id: pipelineId ?? '',
    stage_id:
      existing?.stage_id ??
      defaults.stage_id ??
      stagesOf(pipelineId)[0]?.id ??
      '',
    assignee_id: existing?.assignee?.id ?? '',
    value: Number(existing?.value) || '',
    priority: existing?.priority ?? '',
    due_on: existing?.due_on ?? '',
    labels: [...(existing?.labels || [])],
    conversation_id: defaults.conversation_id ?? null,
  };
  error.value = '';
  dialogRef.value.open();
};

const onContactSelect = contact => {
  if (!form.value.title) form.value.title = contact.name || '';
};

const save = async () => {
  const f = form.value;
  if (!f.title.trim() || !f.contact_id || !f.stage_id) {
    error.value = t('KANBAN.LEAD_MODAL.REQUIRED');
    return;
  }
  const payload = {
    title: f.title.trim(),
    pipeline_id: f.pipeline_id,
    stage_id: f.stage_id,
    contact_id: f.contact_id,
    assignee_id: f.assignee_id || null,
    value: f.value === '' ? null : f.value,
    priority: f.priority || null,
    due_on: f.due_on || null,
    labels: f.labels,
  };
  // conversation_id = display_id da conversa (como o front usa nas rotas).
  if (!lead.value && f.conversation_id) {
    payload.conversation_id = f.conversation_id;
  }
  saving.value = true;
  error.value = '';
  try {
    const { data } = lead.value
      ? await leadsAPI.update(lead.value.id, { lead: payload })
      : await leadsAPI.create({ lead: payload });
    dialogRef.value.close();
    emit('saved', data);
  } catch (e) {
    error.value = apiError(e, t('KANBAN.LEAD_MODAL.SAVE_ERROR'));
  } finally {
    saving.value = false;
  }
};

const remove = async () => {
  // eslint-disable-next-line no-alert
  if (!window.confirm(t('KANBAN.LEAD_MODAL.DELETE_CONFIRM'))) return;
  try {
    await leadsAPI.delete(lead.value.id);
    dialogRef.value.close();
    emit('deleted', lead.value);
  } catch (e) {
    error.value = apiError(e, t('KANBAN.LEAD_MODAL.SAVE_ERROR'));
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
    :title="
      lead
        ? t('KANBAN.LEAD_MODAL.EDIT_TITLE')
        : t('KANBAN.LEAD_MODAL.NEW_TITLE')
    "
    :confirm-button-label="
      lead ? t('KANBAN.LEAD_MODAL.SAVE') : t('KANBAN.LEAD_MODAL.CREATE')
    "
    :is-loading="saving"
    @confirm="save"
  >
    <div class="flex flex-col gap-4">
      <Input
        v-model="form.title"
        :label="`${t('KANBAN.LEAD_MODAL.TITLE')} *`"
        :placeholder="t('KANBAN.LEAD_MODAL.TITLE_PLACEHOLDER')"
        autofocus
      />

      <div class="flex flex-col gap-1">
        <span class="mb-0.5 text-heading-3 text-n-slate-12">
          {{ `${t('KANBAN.LEAD_MODAL.CONTACT')} *` }}
        </span>
        <ContactPicker
          v-model="form.contact_id"
          :initial-contact="initialContact"
          @select="onContactSelect"
        />
      </div>

      <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <label class="flex flex-col gap-1 mb-0">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
            t('KANBAN.LEAD_MODAL.PIPELINE')
          }}</span>
          <Select
            v-model="form.pipeline_id"
            :options="pipelineOptions"
            class="!w-full [&_select]:w-full"
          />
        </label>
        <label class="flex flex-col gap-1 mb-0">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
            t('KANBAN.LEAD_MODAL.STAGE')
          }}</span>
          <Select
            v-model="form.stage_id"
            :options="stageOptions"
            class="!w-full [&_select]:w-full"
          />
        </label>
        <label class="flex flex-col gap-1 mb-0">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
            t('KANBAN.LEAD_MODAL.ASSIGNEE')
          }}</span>
          <Select
            v-model="form.assignee_id"
            :options="agentOptions"
            class="!w-full [&_select]:w-full"
          />
        </label>
        <Input
          v-model="form.value"
          type="number"
          min="0"
          step="0.01"
          :label="t('KANBAN.LEAD_MODAL.VALUE')"
          placeholder="0,00"
        />
        <label class="flex flex-col gap-1 mb-0">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
            t('KANBAN.LEAD_MODAL.PRIORITY')
          }}</span>
          <Select
            v-model="form.priority"
            :options="priorityOptions"
            class="!w-full [&_select]:w-full"
          />
        </label>
        <Input
          v-model="form.due_on"
          type="date"
          :label="t('KANBAN.LEAD_MODAL.DUE_ON')"
        />
      </div>

      <div class="flex flex-col gap-1">
        <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
          t('KANBAN.LEAD_MODAL.LABELS')
        }}</span>
        <TagMultiSelectComboBox
          v-model="form.labels"
          :options="labelOptions"
          :placeholder="t('KANBAN.LEAD_MODAL.LABELS_PLACEHOLDER')"
        />
      </div>

      <p v-if="error" class="mb-0 text-sm text-n-ruby-11">{{ error }}</p>

      <div v-if="lead">
        <Button
          type="button"
          variant="link"
          color="ruby"
          size="sm"
          icon="i-lucide-trash-2"
          :label="t('KANBAN.LEAD_MODAL.DELETE')"
          @click="remove"
        />
      </div>
    </div>
  </Dialog>
</template>

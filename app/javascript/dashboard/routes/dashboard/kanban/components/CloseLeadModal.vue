<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { leadsAPI, apiError } from 'dashboard/api/kanban';
import { LOST_REASON_KEYS, OTHER_REASON } from '../constants';

// Finalizar lead (D63/D64). Uso:
//   const outcome = await modalRef.open(lead, { allowKeepOpen, onlyLost })
// outcome: 'closed' (gravado), 'kept' (manter aberto) ou 'cancelled'.
const { t } = useI18n();

const dialogRef = ref(null);
const lead = ref(null);
const options = ref({});
const result = ref('won');
const value = ref('');
const reasonKey = ref('');
const otherReason = ref('');
const error = ref('');
const saving = ref(false);
let resolveOutcome = null;

const reasonOptions = computed(() => [
  { value: '', label: t('KANBAN.CLOSE.REASON_PLACEHOLDER') },
  ...LOST_REASON_KEYS.map(key => ({
    value: key,
    label: t(`KANBAN.CLOSE.REASONS.${key}`),
  })),
]);

const lostReason = computed(() => {
  if (reasonKey.value === OTHER_REASON) return otherReason.value.trim();
  return reasonKey.value ? t(`KANBAN.CLOSE.REASONS.${reasonKey.value}`) : '';
});

const finish = outcome => {
  resolveOutcome?.(outcome);
  resolveOutcome = null;
  dialogRef.value?.close();
};

const open = (target, { allowKeepOpen = false, onlyLost = false } = {}) => {
  lead.value = target;
  options.value = { allowKeepOpen, onlyLost };
  result.value = onlyLost ? 'lost' : 'won';
  value.value = Number(target.value) || '';
  reasonKey.value = '';
  otherReason.value = '';
  error.value = '';
  dialogRef.value.open();
  return new Promise(resolve => {
    resolveOutcome = resolve;
  });
};

const save = async () => {
  if (result.value === 'lost' && !lostReason.value) {
    error.value = t('KANBAN.CLOSE.REASON_REQUIRED');
    return;
  }
  const payload = { result: result.value };
  if (result.value === 'lost') payload.lost_reason = lostReason.value;
  if (result.value === 'won' && value.value !== '') payload.value = value.value;

  saving.value = true;
  try {
    await leadsAPI.close(lead.value.id, payload);
    finish('closed');
  } catch (e) {
    error.value = apiError(e, t('KANBAN.CLOSE.ERROR'));
  } finally {
    saving.value = false;
  }
};

// Fechar pelo X/Esc conta como cancelar.
const onDialogClose = () => {
  resolveOutcome?.('cancelled');
  resolveOutcome = null;
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="lg"
    :title="t('KANBAN.CLOSE.TITLE')"
    :description="
      lead ? t('KANBAN.CLOSE.DESCRIPTION', { title: lead.title }) : ''
    "
    @close="onDialogClose"
  >
    <div class="flex flex-col gap-4">
      <div v-if="!options.onlyLost" class="grid grid-cols-2 gap-2">
        <button
          v-for="option in ['won', 'lost']"
          :key="option"
          type="button"
          class="flex items-center justify-center gap-2 px-3 py-2 text-sm rounded-lg outline outline-1"
          :class="
            result === option
              ? option === 'won'
                ? 'outline-n-teal-9 bg-n-teal-3 text-n-teal-11'
                : 'outline-n-ruby-9 bg-n-ruby-3 text-n-ruby-11'
              : 'outline-n-weak text-n-slate-11 hover:bg-n-alpha-1'
          "
          @click="result = option"
        >
          <span
            :class="option === 'won' ? 'i-lucide-trophy' : 'i-lucide-circle-x'"
            class="size-4"
          />
          {{ t(`KANBAN.CLOSE.${option === 'won' ? 'WON' : 'LOST'}`) }}
        </button>
      </div>

      <Input
        v-if="result === 'won'"
        v-model="value"
        type="number"
        min="0"
        step="0.01"
        :label="t('KANBAN.LEAD_MODAL.VALUE')"
      />

      <template v-else>
        <label class="flex flex-col gap-1 mb-0">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">
            {{ `${t('KANBAN.CLOSE.REASON')} *` }}
          </span>
          <Select
            v-model="reasonKey"
            :options="reasonOptions"
            class="!w-full [&_select]:w-full"
          />
        </label>
        <Input
          v-if="reasonKey === OTHER_REASON"
          v-model="otherReason"
          maxlength="255"
          :placeholder="t('KANBAN.CLOSE.OTHER_PLACEHOLDER')"
        />
      </template>

      <p v-if="error" class="mb-0 text-sm text-n-ruby-11">{{ error }}</p>
    </div>

    <template #footer>
      <div class="flex flex-wrap items-center justify-end w-full gap-2">
        <Button
          v-if="options.allowKeepOpen"
          type="button"
          variant="ghost"
          color="slate"
          class="me-auto"
          :label="t('KANBAN.CLOSE.KEEP_OPEN')"
          :disabled="saving"
          @click="finish('kept')"
        />
        <Button
          type="button"
          variant="faded"
          color="slate"
          :label="t('KANBAN.CANCEL')"
          :disabled="saving"
          @click="finish('cancelled')"
        />
        <Button
          type="button"
          :color="result === 'won' ? 'teal' : 'ruby'"
          :label="t('KANBAN.CLOSE.CONFIRM')"
          :is-loading="saving"
          @click="save"
        />
      </div>
    </template>
  </Dialog>
</template>

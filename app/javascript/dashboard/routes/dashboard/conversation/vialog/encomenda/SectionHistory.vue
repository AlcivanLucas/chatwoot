<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import { historyChanges } from './payload';

const props = defineProps({
  load: { type: Function, required: true },
  canRestore: { type: Boolean, default: false },
});
const emit = defineEmits(['restore']);

const { t } = useI18n();
const entries = ref(null);
const error = ref('');

const onToggle = async event => {
  if (!event.target.open || entries.value) return;
  error.value = '';
  try {
    entries.value = (await props.load()).map(entry => ({
      ...entry,
      changes: historyChanges(entry),
    }));
  } catch (e) {
    const data = e?.response?.data;
    error.value =
      data?.code === 'SEM_PERMISSAO'
        ? t('VIALOG.EDIT.HISTORY_FORBIDDEN')
        : data?.error || t('VIALOG.ERROR');
  }
};

const show = value => {
  if (value === null || value === '') return '—';
  return typeof value === 'object' ? JSON.stringify(value) : value;
};

// A auditoria do ViaLog devolve só o nome do campo: usa o rótulo do formulário.
const FIELD_KEYS = {
  clienteId: 'SENDER',
  destinatarioNome: 'RECIPIENT',
  destinatarioEndereco: 'ADDRESS',
  destinatarioWhatsapp: 'WHATSAPP',
  linhaId: 'LINE',
  cidadeOrigemId: 'ORIGIN',
  cidadeId: 'DESTINATION',
  viagemId: 'TRIP',
  volumes: 'VOLUMES',
  valorMercadoria: 'GOODS_VALUE',
  valorFrete: 'FREIGHT_VALUE',
  statusEntrega: 'DELIVERY_STATUS',
  statusPagamento: 'PAYMENT_STATUS',
  formaPagamento: 'PAYMENT_METHOD',
  dataPagamento: 'PAYMENT_DATE',
  parcelasBoleto: 'INSTALLMENTS',
  numeroNf: 'INVOICE',
  numeroCte: 'CTE',
  tipoFrete: 'FREIGHT_TYPE',
  observacao: 'NOTES',
  anexos: 'ATTACHMENTS',
};

const line = ({ campo, antes, depois }) => {
  const key = FIELD_KEYS[campo];
  const label = key ? t(`VIALOG.EDIT.${key}`) : campo;
  return `${label}: ${show(antes)} → ${show(depois)}`;
};

const actor = entry =>
  [new Date(entry.criadoEm).toLocaleString('pt-BR'), entry.ator, entry.origem]
    .filter(Boolean)
    .join(' · ');
</script>

<template>
  <details @toggle="onToggle">
    <summary class="text-sm font-medium cursor-pointer text-n-slate-12">
      {{ t('VIALOG.EDIT.HISTORY') }}
    </summary>
    <div class="flex flex-col gap-2 pt-2">
      <p v-if="error" class="mb-0 text-xs text-n-ruby-11">{{ error }}</p>
      <p v-else-if="!entries" class="mb-0 text-xs text-n-slate-11">
        {{ t('VIALOG.LOADING') }}
      </p>
      <p v-else-if="!entries.length" class="mb-0 text-xs text-n-slate-11">
        {{ t('VIALOG.EDIT.NO_HISTORY') }}
      </p>
      <article
        v-for="entry in entries"
        :key="entry.id"
        class="flex flex-col items-start gap-1 p-2 text-xs border rounded-lg border-n-weak"
      >
        <span class="font-medium text-n-slate-12">{{ actor(entry) }}</span>
        <span
          v-for="change in entry.changes"
          :key="change.campo"
          class="break-all text-n-slate-11"
        >
          {{ line(change) }}
        </span>
        <Button
          v-if="canRestore && entry.changes.length"
          link
          xs
          type="button"
          :label="t('VIALOG.EDIT.RESTORE')"
          @click="emit('restore', entry.changes)"
        />
      </article>
    </div>
  </details>
</template>

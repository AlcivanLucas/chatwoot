<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import SelectField from './SelectField.vue';
import { gerarParcelas } from './payload';

const props = defineProps({
  errors: { type: Object, required: true },
  // Listas {value, label} do GET opcoes.
  opcoes: { type: Object, required: true },
  pix: { type: Object, default: null },
  // Pagamento confirmado pelo Sicoob não pode ser alterado.
  locked: { type: Boolean, default: false },
  // Modo corretor: parcelas não vão no payload.
  hideInstallments: { type: Boolean, default: false },
});

const form = defineModel('form', { type: Object, required: true });
const { t } = useI18n();
const count = ref('1');
const firstDue = ref('');

const PIX_FIELDS = [
  'provedor',
  'status',
  'valor',
  'txid',
  'endToEndId',
  'ambiente',
  'expiraEm',
  'pagoEm',
  'pagadorNome',
  'pagadorInstituicao',
];

const methods = computed(() => {
  const list = props.opcoes.formasPagamento || [];
  const current = form.value.formaPagamento;
  return current && !list.some(m => m.value === current)
    ? [...list, { value: current, label: current }]
    : list;
});

const pixRows = computed(() =>
  PIX_FIELDS.filter(key => props.pix?.[key]).map(key => ({
    key,
    value: key.endsWith('Em')
      ? new Date(props.pix[key]).toLocaleString('pt-BR')
      : props.pix[key],
  }))
);

const generate = () => {
  form.value.parcelasBoleto = gerarParcelas(count.value, firstDue.value);
};
</script>

<template>
  <section class="flex flex-col gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.STATUS') }}
    </h4>
    <div class="grid gap-2 sm:grid-cols-2">
      <SelectField
        v-model="form.statusEntrega"
        :label="t('VIALOG.EDIT.DELIVERY_STATUS')"
        :options="opcoes.statusEntrega"
        :error="errors.statusEntrega"
      />
      <SelectField
        v-model="form.statusPagamento"
        :label="t('VIALOG.EDIT.PAYMENT_STATUS')"
        :options="opcoes.statusPagamento"
        :error="errors.statusPagamento"
        :disabled="locked"
      />
      <SelectField
        v-model="form.formaPagamento"
        :label="t('VIALOG.EDIT.PAYMENT_METHOD')"
        :options="methods"
        :placeholder="t('VIALOG.EDIT.SELECT')"
        :error="errors.formaPagamento"
        :disabled="locked"
      />
      <Input
        v-if="
          form.statusPagamento === 'PAGO' && form.formaPagamento !== 'Boleto'
        "
        v-model="form.dataPagamento"
        size="sm"
        type="date"
        :label="t('VIALOG.EDIT.PAYMENT_DATE')"
        :disabled="locked"
        :message="errors.dataPagamento"
        :message-type="errors.dataPagamento ? 'error' : 'info'"
      />
    </div>
    <p v-if="locked" class="mb-0 text-xs text-n-blue-11">
      {{ t('VIALOG.EDIT.SICOOB_LOCKED') }}
    </p>

    <div
      v-if="form.formaPagamento === 'Boleto' && !hideInstallments"
      class="flex flex-col gap-2 p-3 border rounded-lg border-n-weak"
    >
      <span class="text-xs font-medium text-n-slate-12">
        {{ t('VIALOG.EDIT.INSTALLMENTS') }}
      </span>
      <div class="flex flex-wrap items-end gap-2">
        <Input
          v-model="count"
          size="sm"
          type="number"
          min="1"
          max="48"
          :label="t('VIALOG.EDIT.INSTALLMENT_COUNT')"
        />
        <Input
          v-model="firstDue"
          size="sm"
          type="date"
          :label="t('VIALOG.EDIT.FIRST_DUE')"
        />
        <Button
          sm
          slate
          faded
          type="button"
          :label="t('VIALOG.EDIT.GENERATE')"
          :disabled="!firstDue || form.parcelasBoleto.some(p => p.boletoId)"
          @click="generate"
        />
      </div>
      <div
        v-for="(parcela, index) in form.parcelasBoleto"
        :key="index"
        class="flex items-center gap-2"
      >
        <span class="text-xs text-n-slate-11">
          {{ parcela.nossoNumero || `${index + 1}.` }}
        </span>
        <Input
          v-model="parcela.vencimento"
          size="sm"
          type="date"
          :aria-label="t('VIALOG.EDIT.DUE_DATE')"
          :disabled="!!parcela.boletoId"
        />
        <SelectField
          v-model="parcela.status"
          class="flex-1 [&>span]:sr-only"
          :label="t('VIALOG.EDIT.STATUS')"
          :options="opcoes.statusParcela"
          :disabled="!!parcela.boletoId"
        />
      </div>
      <p v-if="errors.parcelasBoleto" class="mb-0 text-xs text-n-ruby-11">
        {{ errors.parcelasBoleto }}
      </p>
    </div>

    <details v-if="pixRows.length" class="text-xs text-n-slate-11">
      <summary class="cursor-pointer text-n-slate-12">
        {{ t('VIALOG.EDIT.PIX') }}
      </summary>
      <dl class="grid gap-x-3 gap-y-1 pt-2 grid-cols-[auto_1fr]">
        <template v-for="row in pixRows" :key="row.key">
          <dt>{{ t(`VIALOG.EDIT.PIX_FIELDS.${row.key}`) }}</dt>
          <dd class="break-all text-n-slate-12">{{ row.value }}</dd>
        </template>
      </dl>
    </details>
  </section>
</template>

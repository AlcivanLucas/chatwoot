<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import SelectField from './SelectField.vue';
import CheckField from './CheckField.vue';

const props = defineProps({
  errors: { type: Object, required: true },
  opcoes: { type: Object, required: true },
  viagens: { type: Array, required: true },
  // Rótulos dos valores atuais, para o que não vier mais nas listas.
  labels: { type: Object, default: () => ({}) },
  original: { type: Object, required: true },
  locked: { type: Boolean, default: false },
});

const form = defineModel('form', { type: Object, required: true });
const { t } = useI18n();

const withCurrent = (options, field, labelKey) => {
  const value = form.value[field];
  if (!value || options.some(o => o.value === value)) return options;
  const label =
    value === props.original[field] ? props.labels[labelKey] : undefined;
  return [...options, { value, label: label || value }];
};

const cityOptions = computed(() =>
  (props.opcoes.cidades || []).map(c => ({ value: c.id, label: c.nome }))
);

const linhas = computed(() =>
  withCurrent(
    (props.opcoes.linhas || []).map(l => ({ value: l.id, label: l.nome })),
    'linhaId',
    'linha'
  )
);

const origens = computed(() =>
  withCurrent(cityOptions.value, 'cidadeOrigemId', 'cidadeOrigem')
);

const destinos = computed(() => {
  const linha = props.opcoes.linhas?.find(l => l.id === form.value.linhaId);
  const ids = linha?.cidadesDesembarque || [];
  return withCurrent(
    cityOptions.value.filter(c => ids.includes(c.value)),
    'cidadeId',
    'cidade'
  );
});

const viagemOptions = computed(() =>
  withCurrent(
    props.viagens.map(v => ({ value: v.id, label: v.nome })),
    'viagemId',
    'viagem'
  )
);

const changeLinha = value => {
  form.value.linhaId = value;
  form.value.cidadeId = '';
  form.value.viagemId = '';
};

const toggleRedespacho = value => {
  form.value.redespacho = value;
  if (!value) form.value.redespachoDestino = '';
};
</script>

<template>
  <section class="flex flex-col gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.ROUTE') }}
    </h4>
    <SelectField
      :model-value="form.linhaId"
      :label="t('VIALOG.EDIT.LINE')"
      :options="linhas"
      :placeholder="t('VIALOG.EDIT.SELECT')"
      :error="errors.linhaId"
      :disabled="locked"
      @update:model-value="changeLinha"
    />
    <div class="grid gap-2 sm:grid-cols-2">
      <SelectField
        v-model="form.cidadeOrigemId"
        :label="t('VIALOG.EDIT.ORIGIN')"
        :options="origens"
        :placeholder="t('VIALOG.EDIT.SELECT')"
        :error="errors.cidadeOrigemId"
      />
      <SelectField
        v-model="form.cidadeId"
        :label="t('VIALOG.EDIT.DESTINATION')"
        :options="destinos"
        :placeholder="t('VIALOG.EDIT.SELECT')"
        :error="errors.cidadeId"
      />
    </div>
    <SelectField
      v-model="form.viagemId"
      :label="t('VIALOG.EDIT.TRIP')"
      :options="viagemOptions"
      :placeholder="t('VIALOG.EDIT.SELECT')"
      :error="errors.viagemId"
      :disabled="!form.linhaId"
    />
    <CheckField
      :model-value="form.redespacho"
      :label="t('VIALOG.EDIT.RESHIPMENT')"
      @update:model-value="toggleRedespacho"
    />
    <Input
      v-if="form.redespacho"
      v-model="form.redespachoDestino"
      size="sm"
      :label="t('VIALOG.EDIT.FINAL_DESTINATION')"
      :message="errors.redespachoDestino"
      :message-type="errors.redespachoDestino ? 'error' : 'info'"
    />
  </section>
</template>

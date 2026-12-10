<script setup>
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import SearchSelect from './SearchSelect.vue';
import SelectField from './SelectField.vue';

const props = defineProps({
  errors: { type: Object, required: true },
  searchCtes: { type: Function, required: true },
  freightTypes: { type: Array, required: true },
  locked: { type: Boolean, default: false },
});

const form = defineModel('form', { type: Object, required: true });
const { t } = useI18n();

const search = async q =>
  (await props.searchCtes(q)).map(cte => ({
    ...cte,
    titulo: `CT-e ${cte.documento} / ${cte.serie}`,
    detalhe: [cte.numeroNfe && `NF-e ${cte.numeroNfe}`, cte.remetente]
      .filter(Boolean)
      .join(' · '),
  }));

const linkCte = cte => {
  form.value.sintraDocumentoId = cte.id;
  form.value.numeroCte = cte.documento;
};

const unlinkCte = () => {
  form.value.sintraDocumentoId = '';
  form.value.numeroCte = '';
};
</script>

<template>
  <section class="flex flex-col gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.EXTRAS') }}
    </h4>
    <div class="grid gap-2 sm:grid-cols-2">
      <Input
        v-model="form.numeroNf"
        size="sm"
        :label="t('VIALOG.EDIT.INVOICE')"
        :message="errors.numeroNf"
        :message-type="errors.numeroNf ? 'error' : 'info'"
      />
      <Input
        v-model="form.numeroCte"
        size="sm"
        :label="t('VIALOG.EDIT.CTE')"
        :disabled="!!form.sintraDocumentoId"
        :message="errors.numeroCte"
        :message-type="errors.numeroCte ? 'error' : 'info'"
      />
    </div>
    <div v-if="form.sintraDocumentoId" class="flex items-center gap-2 text-xs">
      <span class="text-n-blue-11">{{ t('VIALOG.EDIT.CTE_LINKED') }}</span>
      <Button
        link
        xs
        type="button"
        :label="t('VIALOG.EDIT.CLEAR')"
        @click="unlinkCte"
      />
    </div>
    <SearchSelect
      :search="search"
      :placeholder="t('VIALOG.EDIT.SEARCH_CTE')"
      @select="linkCte"
    />
    <SelectField
      v-model="form.tipoFrete"
      :label="t('VIALOG.EDIT.FREIGHT_TYPE')"
      :options="freightTypes"
    />
    <TextArea
      v-model="form.observacao"
      :label="t('VIALOG.EDIT.NOTES')"
      :max-length="2000"
      :disabled="locked"
      :message="errors.observacao"
      :message-type="errors.observacao ? 'error' : 'info'"
    />
  </section>
</template>

<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import SearchSelect from './SearchSelect.vue';

const props = defineProps({
  errors: { type: Object, required: true },
  customerName: { type: String, default: '' },
  searchCustomers: { type: Function, required: true },
});

const form = defineModel('form', { type: Object, required: true });
const { t } = useI18n();
// Nome do cliente escolhido; some se o id mudar por fora (restaurar histórico).
const selected = ref({ id: form.value.clienteId, nome: props.customerName });

const search = async q =>
  (await props.searchCustomers(q)).map(c => ({
    ...c,
    titulo: c.nome,
    detalhe: [c.cidade, c.estado].filter(Boolean).join('/'),
  }));

// Como no ViaLog: escolher o cliente preenche o destinatário.
const selectCustomer = customer => {
  selected.value = customer;
  form.value.clienteId = customer.id;
  form.value.destinatarioNome = customer.nome;
  if (customer.whatsapp) form.value.destinatarioWhatsapp = customer.whatsapp;
  if (customer.endereco) form.value.destinatarioEndereco = customer.endereco;
};

const clearCustomer = () => {
  form.value.clienteId = '';
};

const setWhatsapp = value => {
  form.value.destinatarioWhatsapp = String(value).replace(/\D/g, '');
};
</script>

<template>
  <section class="flex flex-col gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.SENDER') }}
    </h4>
    <div v-if="form.clienteId" class="flex items-center gap-2 text-sm">
      <span class="text-n-slate-12">{{
        (selected.id === form.clienteId && selected.nome) || form.clienteId
      }}</span>
      <Button
        link
        xs
        type="button"
        :label="t('VIALOG.EDIT.CLEAR')"
        @click="clearCustomer"
      />
    </div>
    <SearchSelect
      :search="search"
      :placeholder="t('VIALOG.EDIT.SEARCH_CUSTOMER')"
      @select="selectCustomer"
    />

    <h4 class="pt-2 text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.RECIPIENT') }}
    </h4>
    <Input
      v-model="form.destinatarioNome"
      size="sm"
      :label="t('VIALOG.EDIT.NAME')"
      :message="errors.destinatarioNome"
      :message-type="errors.destinatarioNome ? 'error' : 'info'"
    />
    <div class="grid gap-2 sm:grid-cols-2">
      <Input
        v-model="form.destinatarioEndereco"
        size="sm"
        :label="t('VIALOG.EDIT.ADDRESS')"
        :message="errors.destinatarioEndereco"
        :message-type="errors.destinatarioEndereco ? 'error' : 'info'"
      />
      <Input
        :model-value="form.destinatarioWhatsapp"
        size="sm"
        inputmode="numeric"
        :label="t('VIALOG.EDIT.WHATSAPP')"
        :message="errors.destinatarioWhatsapp"
        :message-type="errors.destinatarioWhatsapp ? 'error' : 'info'"
        @update:model-value="setWhatsapp"
      />
    </div>
  </section>
</template>

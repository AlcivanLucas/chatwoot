<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ContactAPI from 'dashboard/api/contacts';
import { customersAPI, apiError } from 'dashboard/api/kanban';

// Busca de contato (nome/telefone) com atalho para cadastrar sem sair da tela.
const props = defineProps({
  modelValue: { type: [Number, String], default: null },
  // { id, name, phone_number } do contato já selecionado (edição).
  initialContact: { type: Object, default: null },
  hasError: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue', 'select']);

const { t } = useI18n();

const results = ref(props.initialContact ? [props.initialContact] : []);
const selected = ref(props.initialContact);
const loading = ref(false);

const describe = c => [c.name, c.phone_number].filter(Boolean).join(' · ');
const options = computed(() =>
  results.value.map(c => ({ value: c.id, label: describe(c) }))
);

const runSearch = async query => {
  loading.value = true;
  try {
    const { data } = query
      ? await ContactAPI.search(query)
      : await ContactAPI.get(1);
    results.value = data.payload || [];
  } catch {
    results.value = [];
  } finally {
    loading.value = false;
  }
};
const onSearch = useDebounceFn(runSearch, 300);

const choose = contact => {
  selected.value = contact;
  if (contact && !results.value.some(c => c.id === contact.id)) {
    results.value = [contact, ...results.value];
  }
  emit('update:modelValue', contact?.id || null);
  if (contact) emit('select', contact);
};
const onChange = id => choose(results.value.find(c => c.id === id) || null);

// --- Cadastro rápido ---
const creating = ref(false);
const saving = ref(false);
const createError = ref('');
const emptyForm = () => ({
  name: '',
  phone_number: '',
  email: '',
  customer_id: '',
});
const form = ref(emptyForm());
const customerOptions = ref([]);

const searchCustomers = useDebounceFn(async query => {
  try {
    const { data } = await customersAPI.get({ q: query || undefined });
    customerOptions.value = (data.payload || []).map(c => ({
      value: c.id,
      label: c.name,
    }));
  } catch {
    customerOptions.value = [];
  }
}, 300);

// Chatwoot exige E.164: tira espaços/traços e garante o "+".
const normalizePhone = value => {
  const cleaned = (value || '').replace(/[^\d+]/g, '');
  return cleaned && !cleaned.startsWith('+') ? `+${cleaned}` : cleaned;
};

const toggleCreate = () => {
  creating.value = !creating.value;
  createError.value = '';
  form.value = emptyForm();
};

const createContact = async () => {
  if (!form.value.name.trim()) {
    createError.value = t('KANBAN.CONTACT_PICKER.NAME_REQUIRED');
    return;
  }
  saving.value = true;
  createError.value = '';
  let contact;
  try {
    const { data } = await ContactAPI.create({
      name: form.value.name.trim(),
      phone_number: normalizePhone(form.value.phone_number) || undefined,
      email: form.value.email.trim() || undefined,
    });
    contact = data.payload.contact;
  } catch (error) {
    createError.value = apiError(error, t('KANBAN.CONTACT_PICKER.ERROR'));
    saving.value = false;
    return;
  }
  // Contato já existe: seleciona antes de vincular, para não duplicar em nova tentativa.
  choose(contact);
  const customerId = form.value.customer_id;
  creating.value = false;
  saving.value = false;
  if (customerId) {
    try {
      await customersAPI.linkContact(customerId, contact.id);
    } catch (error) {
      useAlert(apiError(error, t('KANBAN.CONTACT_PICKER.LINK_ERROR')));
    }
  }
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <div class="flex items-start gap-2">
      <ComboBox
        :model-value="modelValue || ''"
        :options="options"
        :display-label="selected ? describe(selected) : ''"
        :placeholder="t('KANBAN.CONTACT_PICKER.PLACEHOLDER')"
        :search-placeholder="t('KANBAN.CONTACT_PICKER.SEARCH_PLACEHOLDER')"
        :empty-state="t('KANBAN.CONTACT_PICKER.EMPTY')"
        :loading="loading"
        :has-error="hasError"
        use-api-results
        class="flex-1"
        @open="results.length <= 1 && runSearch('')"
        @search="onSearch"
        @update:model-value="onChange"
      />
      <Button
        type="button"
        variant="faded"
        color="slate"
        icon="i-lucide-user-plus"
        class="shrink-0 h-10"
        :label="t('KANBAN.CONTACT_PICKER.NEW')"
        @click="toggleCreate"
      />
    </div>

    <!-- Enter aqui não deve enviar o formulário do modal -->
    <div
      v-if="creating"
      class="flex flex-col gap-3 p-3 border rounded-lg border-n-weak bg-n-alpha-1"
      @keydown.enter.prevent
    >
      <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
        <Input
          v-model="form.name"
          :label="t('KANBAN.CONTACT_PICKER.NAME')"
          autofocus
        />
        <Input
          v-model="form.phone_number"
          :label="t('KANBAN.CONTACT_PICKER.PHONE')"
          placeholder="+55 86 99999-0000"
          :message="t('KANBAN.CONTACT_PICKER.PHONE_HINT')"
          type="tel"
        />
        <Input
          v-model="form.email"
          :label="t('KANBAN.CONTACT_PICKER.EMAIL')"
          type="email"
        />
        <div class="flex flex-col gap-1">
          <span class="mb-0.5 text-heading-3 text-n-slate-12">
            {{ t('KANBAN.CONTACT_PICKER.CUSTOMER') }}
          </span>
          <ComboBox
            v-model="form.customer_id"
            :options="customerOptions"
            :placeholder="t('KANBAN.CONTACT_PICKER.NO_CUSTOMER')"
            use-api-results
            @open="searchCustomers('')"
            @search="searchCustomers"
          />
        </div>
      </div>
      <p v-if="createError" class="mb-0 text-sm text-n-ruby-11">
        {{ createError }}
      </p>
      <div class="flex justify-end gap-2">
        <Button
          type="button"
          variant="ghost"
          color="slate"
          size="sm"
          :label="t('KANBAN.CANCEL')"
          @click="toggleCreate"
        />
        <Button
          type="button"
          size="sm"
          :label="t('KANBAN.CONTACT_PICKER.SAVE')"
          :is-loading="saving"
          @click="createContact"
        />
      </div>
    </div>
  </div>
</template>

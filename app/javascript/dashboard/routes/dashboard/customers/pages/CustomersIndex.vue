<script setup>
import { ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import { customersAPI, apiError } from 'dashboard/api/kanban';

// ponytail: tamanho de página fixo, deve bater com o per_page do back-end.
const PER_PAGE = 25;

const { t } = useI18n();
const router = useRouter();

const search = ref('');
const page = ref(1);
const rows = ref([]);
const count = ref(0);
const loading = ref(true);
const error = ref('');

const load = async () => {
  try {
    const { data } = await customersAPI.get({
      q: search.value.trim() || undefined,
      page: page.value,
    });
    rows.value = data.payload || [];
    count.value = data.meta?.count ?? rows.value.length;
    error.value = '';
  } catch (e) {
    error.value = apiError(e, t('CUSTOMERS.LOAD_ERROR'));
  } finally {
    loading.value = false;
  }
};

const onSearch = useDebounceFn(() => {
  if (page.value === 1) load();
  else page.value = 1;
}, 300);

watch(search, onSearch);
watch(page, load);
load();

const show = customer =>
  router.push({
    name: 'customers_show',
    params: { customerId: customer.id },
  });

// --- Novo cliente ---
const dialogRef = ref(null);
const form = ref({});
const formError = ref('');
const saving = ref(false);

const openNew = () => {
  form.value = { name: '', email: '', phone_number: '', notes: '' };
  formError.value = '';
  dialogRef.value.open();
};

const create = async () => {
  if (!form.value.name.trim()) {
    formError.value = t('CUSTOMERS.NAME_REQUIRED');
    return;
  }
  saving.value = true;
  try {
    const { data } = await customersAPI.create({ customer: form.value });
    dialogRef.value.close();
    show(data.payload || data);
  } catch (e) {
    formError.value = apiError(e, t('CUSTOMERS.SAVE_ERROR'));
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <header
      class="flex flex-wrap items-center gap-3 px-5 py-3 border-b border-n-weak"
    >
      <h1 class="mb-0 mr-auto text-base font-medium text-n-slate-12">
        {{ t('CUSTOMERS.TITLE') }}
      </h1>
      <Input
        v-model="search"
        size="sm"
        type="search"
        :placeholder="t('CUSTOMERS.SEARCH')"
        class="w-64"
      />
      <Button
        size="sm"
        icon="i-lucide-plus"
        :label="t('CUSTOMERS.NEW')"
        @click="openNew"
      />
    </header>

    <div class="flex flex-col flex-1 gap-4 p-5">
      <p v-if="loading" class="text-sm text-n-slate-11">
        {{ t('KANBAN.LOADING') }}
      </p>
      <p v-else-if="error" class="text-sm text-n-ruby-11">{{ error }}</p>
      <p v-else-if="!rows.length" class="text-sm text-n-slate-11">
        {{ t('CUSTOMERS.EMPTY') }}
      </p>
      <div
        v-else
        class="overflow-x-auto border rounded-xl border-n-weak bg-n-solid-2"
      >
        <table class="w-full text-sm text-start">
          <thead class="text-xs text-n-slate-11">
            <tr class="border-b border-n-weak">
              <th class="px-4 py-2 font-medium text-start">
                {{ t('CUSTOMERS.FIELDS.NAME') }}
              </th>
              <th class="px-4 py-2 font-medium text-start">
                {{ t('CUSTOMERS.FIELDS.PHONE') }}
              </th>
              <th class="px-4 py-2 font-medium text-start">
                {{ t('CUSTOMERS.FIELDS.EMAIL') }}
              </th>
              <th class="px-4 py-2 font-medium text-end">
                {{ t('CUSTOMERS.CONTACTS_TITLE') }}
              </th>
              <th class="px-4 py-2 font-medium text-end">
                {{ t('CUSTOMERS.LEADS_TITLE') }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="customer in rows"
              :key="customer.id"
              class="border-b cursor-pointer last:border-0 border-n-weak hover:bg-n-alpha-1"
              @click="show(customer)"
            >
              <td class="px-4 py-2.5 font-medium text-n-blue-11">
                {{ customer.name }}
              </td>
              <td class="px-4 py-2.5 text-n-slate-11">
                {{ customer.phone_number }}
              </td>
              <td class="px-4 py-2.5 text-n-slate-11">{{ customer.email }}</td>
              <td class="px-4 py-2.5 text-end text-n-slate-12 tabular-nums">
                {{ customer.contacts_count || 0 }}
              </td>
              <td class="px-4 py-2.5 text-end text-n-slate-12 tabular-nums">
                {{ customer.leads_count || 0 }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <PaginationFooter
        v-if="count > PER_PAGE"
        v-model:current-page="page"
        :total-items="count"
        :items-per-page="PER_PAGE"
      />
    </div>

    <Dialog
      ref="dialogRef"
      :title="t('CUSTOMERS.NEW')"
      :confirm-button-label="t('KANBAN.CREATE')"
      :is-loading="saving"
      width="xl"
      @confirm="create"
    >
      <div class="flex flex-col gap-4">
        <Input
          v-model="form.name"
          :label="`${t('CUSTOMERS.FIELDS.NAME')} *`"
          autofocus
        />
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <Input
            v-model="form.phone_number"
            :label="t('CUSTOMERS.FIELDS.PHONE')"
            type="tel"
          />
          <Input
            v-model="form.email"
            :label="t('CUSTOMERS.FIELDS.EMAIL')"
            type="email"
          />
        </div>
        <TextArea
          v-model="form.notes"
          :label="t('CUSTOMERS.FIELDS.NOTES')"
          :max-length="2000"
        />
        <p v-if="formError" class="mb-0 text-sm text-n-ruby-11">
          {{ formError }}
        </p>
      </div>
    </Dialog>
  </div>
</template>

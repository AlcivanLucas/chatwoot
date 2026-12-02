<script setup>
import { ref, computed, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import ContactPicker from '../../kanban/components/ContactPicker.vue';
import LeadCard from '../../kanban/components/LeadCard.vue';
import LeadModal from '../../kanban/components/LeadModal.vue';
import { customersAPI, apiError } from 'dashboard/api/kanban';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const customerId = computed(() => route.params.customerId);
const customer = ref(null);
const form = ref({});
const error = ref('');
const saving = ref(false);
const pickerKey = ref(0);
const leadModal = ref(null);

const load = async () => {
  try {
    const { data } = await customersAPI.show(customerId.value);
    customer.value = data;
    form.value = {
      name: data.name || '',
      email: data.email || '',
      phone_number: data.phone_number || '',
      notes: data.notes || '',
    };
    error.value = '';
  } catch (e) {
    error.value = apiError(e, t('CUSTOMERS.LOAD_ERROR'));
  }
};

const attempt = async (request, successMessage) => {
  try {
    await request();
    if (successMessage) useAlert(successMessage);
    return true;
  } catch (e) {
    useAlert(apiError(e, t('CUSTOMERS.SAVE_ERROR')));
    return false;
  }
};

const save = async () => {
  if (!form.value.name.trim()) {
    useAlert(t('CUSTOMERS.NAME_REQUIRED'));
    return;
  }
  saving.value = true;
  await attempt(
    () => customersAPI.update(customerId.value, { customer: form.value }),
    t('CUSTOMERS.SAVED')
  );
  saving.value = false;
  load();
};

const remove = async () => {
  if (
    // eslint-disable-next-line no-alert
    !window.confirm(
      t('CUSTOMERS.DELETE_CONFIRM', { name: customer.value.name })
    )
  )
    return;
  if (await attempt(() => customersAPI.delete(customerId.value))) {
    router.push({ name: 'customers_index' });
  }
};

const link = async contact => {
  await attempt(() => customersAPI.linkContact(customerId.value, contact.id));
  pickerKey.value += 1; // limpa a busca
  load();
};

const unlink = async contact => {
  await attempt(() => customersAPI.unlinkContact(customerId.value, contact.id));
  load();
};

const newLead = () =>
  leadModal.value.open(null, { contact: customer.value.contacts?.[0] });

watch(customerId, id => id && load(), { immediate: true });
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <header
      class="flex flex-wrap items-center gap-3 px-5 py-3 border-b border-n-weak"
    >
      <router-link
        :to="{ name: 'customers_index' }"
        class="flex items-center gap-1 text-sm text-n-slate-11 hover:text-n-slate-12"
      >
        <span class="i-lucide-chevron-left size-4" />
        {{ t('CUSTOMERS.TITLE') }}
      </router-link>
      <h1 class="mb-0 mr-auto text-base font-medium truncate text-n-slate-12">
        {{ customer?.name }}
      </h1>
      <Button
        v-if="customer"
        variant="ghost"
        color="ruby"
        size="sm"
        icon="i-lucide-trash-2"
        :label="t('CUSTOMERS.DELETE')"
        @click="remove"
      />
    </header>

    <p v-if="error" class="p-6 text-sm text-n-ruby-11">{{ error }}</p>

    <div
      v-else-if="customer"
      class="grid items-start gap-5 p-5 lg:grid-cols-[22rem_1fr]"
    >
      <div class="flex flex-col gap-5">
        <form
          class="flex flex-col gap-4 p-4 border rounded-xl bg-n-solid-2 border-n-weak"
          @submit.prevent="save"
        >
          <Input
            v-model="form.name"
            :label="`${t('CUSTOMERS.FIELDS.NAME')} *`"
          />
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
          <TextArea
            v-model="form.notes"
            :label="t('CUSTOMERS.FIELDS.NOTES')"
            :max-length="2000"
          />
          <Button
            type="submit"
            size="sm"
            :label="t('KANBAN.SAVE')"
            :is-loading="saving"
          />
        </form>

        <section
          class="flex flex-col gap-3 p-4 border rounded-xl bg-n-solid-2 border-n-weak"
        >
          <h2 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('CUSTOMERS.CONTACTS_TITLE') }}
          </h2>
          <ul v-if="customer.contacts?.length" class="flex flex-col gap-2">
            <li
              v-for="contact in customer.contacts"
              :key="contact.id"
              class="flex items-center gap-2"
            >
              <Avatar
                :name="contact.name || '?'"
                :src="contact.thumbnail || ''"
                :size="28"
                rounded-full
              />
              <router-link
                :to="{
                  name: 'contacts_edit',
                  params: { contactId: contact.id },
                }"
                class="flex flex-col flex-1 min-w-0"
              >
                <span class="text-sm truncate text-n-slate-12">
                  {{ contact.name }}
                </span>
                <span class="text-xs text-n-slate-11">
                  {{ contact.phone_number }}
                </span>
              </router-link>
              <Button
                variant="ghost"
                color="slate"
                size="xs"
                icon="i-lucide-unlink"
                :title="t('CUSTOMERS.UNLINK')"
                :aria-label="t('CUSTOMERS.UNLINK')"
                @click="unlink(contact)"
              />
            </li>
          </ul>
          <p v-else class="mb-0 text-sm text-n-slate-11">
            {{ t('CUSTOMERS.NO_CONTACTS') }}
          </p>
          <div class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('CUSTOMERS.ADD_CONTACT') }}
            </span>
            <ContactPicker :key="pickerKey" @select="link" />
          </div>
        </section>
      </div>

      <section class="flex flex-col gap-3">
        <div class="flex items-center gap-2">
          <h2 class="flex-1 mb-0 text-sm font-medium text-n-slate-12">
            {{ t('CUSTOMERS.LEADS_TITLE') }}
          </h2>
          <Button
            size="sm"
            icon="i-lucide-plus"
            :label="t('KANBAN.NEW_LEAD')"
            @click="newLead"
          />
        </div>
        <div
          v-if="customer.leads?.length"
          class="grid gap-2 grid-cols-[repeat(auto-fill,minmax(17rem,1fr))]"
        >
          <LeadCard
            v-for="lead in customer.leads"
            :key="lead.id"
            :lead="lead"
            show-stage
            @edit="leadModal.open($event)"
          />
        </div>
        <p v-else class="mb-0 text-sm text-n-slate-11">
          {{ t('CUSTOMERS.NO_LEADS') }}
        </p>
      </section>
    </div>

    <LeadModal ref="leadModal" @saved="load" @deleted="load" />
  </div>
</template>

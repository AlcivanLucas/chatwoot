<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import LeadCard from './LeadCard.vue';
import LeadModal from './LeadModal.vue';
import { leadsAPI } from 'dashboard/api/kanban';

// Seção "Leads" do painel de contato da conversa.
const props = defineProps({
  contactId: { type: Number, required: true },
  conversationId: { type: [Number, String], default: null },
});

const { t } = useI18n();
const getContact = useMapGetter('contacts/getContact');
const leads = ref([]);
const leadModal = ref(null);

const load = async () => {
  try {
    const { data } = await leadsAPI.get({ contact_id: props.contactId });
    leads.value = data.payload || [];
  } catch {
    leads.value = [];
  }
};

const newLead = () => {
  const contact = getContact.value(props.contactId);
  leadModal.value.open(null, {
    contact: {
      id: props.contactId,
      name: contact?.name,
      phone_number: contact?.phone_number,
    },
    conversation_id: props.conversationId,
  });
};

watch(() => props.contactId, load, { immediate: true });
</script>

<template>
  <div class="flex flex-col gap-2 px-2 pb-2">
    <LeadCard
      v-for="lead in leads"
      :key="lead.id"
      :lead="lead"
      show-stage
      @edit="leadModal.open($event)"
    />
    <p v-if="!leads.length" class="mb-0 text-sm text-n-slate-11">
      {{ t('KANBAN.PANEL.EMPTY') }}
    </p>
    <div>
      <Button
        variant="link"
        size="sm"
        icon="i-lucide-plus"
        :label="t('KANBAN.NEW_LEAD')"
        @click="newLead"
      />
    </div>
    <LeadModal ref="leadModal" @saved="load" @deleted="load" />
  </div>
</template>

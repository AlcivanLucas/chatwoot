<script setup>
import { computed } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CardPriorityIcon from 'dashboard/components-next/Conversation/ConversationCard/CardPriorityIcon.vue';
import { money, formatDate, dueStatus } from '../helpers';

const props = defineProps({
  lead: { type: Object, required: true },
  // Mostra "Funil › Etapa" (fora do quadro: cliente, painel da conversa).
  showStage: { type: Boolean, default: false },
});
const emit = defineEmits(['edit']);

const { t } = useI18n();
const router = useRouter();
const getInbox = useMapGetter('inboxes/getInbox');
const accountLabels = useMapGetter('labels/getLabels');
const getPipeline = useMapGetter('kanbanPipelines/getPipeline');

const contactName = computed(() => props.lead.contact?.name || '—');

// Objeto completo da caixa (store) para o ícone do canal; cai no do card.
const inbox = computed(() => {
  const id = props.lead.inbox?.id;
  if (!id) return null;
  const full = getInbox.value(id);
  return full.id ? full : props.lead.inbox;
});

const labelChips = computed(() =>
  (props.lead.labels || []).map(title => ({
    title,
    color: accountLabels.value.find(l => l.title === title)?.color || '#94a3b8',
  }))
);

const due = computed(() => {
  const status = dueStatus(props.lead.due_on);
  const map = {
    none: ['text-n-amber-11', t('KANBAN.DUE.NONE')],
    overdue: ['text-n-ruby-11', status.label],
    today: ['text-n-teal-11', t('KANBAN.DUE.TODAY')],
    tomorrow: ['text-n-slate-11', t('KANBAN.DUE.TOMORROW')],
    future: ['text-n-slate-11', status.label],
  };
  const [tone, label] = map[status.kind];
  return { tone, label };
});

const stagePath = computed(() => {
  const pipeline = getPipeline.value(props.lead.pipeline_id);
  const stage = pipeline?.stages?.find(s => s.id === props.lead.stage_id);
  return [pipeline?.name, stage?.name].filter(Boolean).join(' › ');
});

const open = () => {
  if (props.lead.conversation_id) {
    router.push({
      name: 'inbox_conversation',
      params: { conversation_id: props.lead.conversation_id },
    });
  } else if (props.lead.contact?.id) {
    router.push({
      name: 'contacts_edit',
      params: { contactId: props.lead.contact.id },
    });
  }
};
</script>

<template>
  <article
    class="group flex gap-2.5 p-3 border rounded-lg cursor-pointer bg-n-solid-2 border-n-weak hover:border-n-slate-7"
    @click="open"
  >
    <Avatar
      :name="contactName"
      :src="lead.contact?.thumbnail || ''"
      :size="32"
      :inbox="inbox"
      rounded-full
      class="shrink-0"
    />
    <div class="flex flex-col flex-1 min-w-0 gap-1">
      <div class="flex items-center gap-2 text-xs text-n-slate-11">
        <span class="flex-1 truncate">{{ contactName }}</span>
        <span class="shrink-0 tabular-nums">
          {{ formatDate(lead.created_at) }}
        </span>
      </div>
      <p class="mb-0 text-sm font-medium truncate text-n-blue-11">
        {{ lead.title }}
      </p>
      <p v-if="showStage && stagePath" class="mb-0 text-xs text-n-slate-11">
        {{ stagePath }}
      </p>
      <div
        v-if="Number(lead.value) || labelChips.length || lead.priority"
        class="flex flex-wrap items-center gap-1.5 text-xs"
      >
        <span v-if="Number(lead.value)" class="font-medium text-n-slate-12">
          {{ money(lead.value) }}
        </span>
        <span
          v-for="label in labelChips"
          :key="label.title"
          class="inline-flex items-center gap-1 px-1.5 py-px rounded bg-n-alpha-2 text-n-slate-11"
        >
          <span
            class="rounded-full size-1.5"
            :style="{ backgroundColor: label.color }"
          />
          {{ label.title }}
        </span>
        <CardPriorityIcon :priority="lead.priority || ''" />
      </div>
      <div class="flex items-center gap-2 text-xs">
        <button
          type="button"
          class="flex items-center justify-center transition-opacity rounded opacity-0 size-5 text-n-slate-11 hover:text-n-slate-12 hover:bg-n-alpha-2 group-hover:opacity-100 focus:opacity-100"
          :title="t('KANBAN.EDIT_LEAD')"
          :aria-label="t('KANBAN.EDIT_LEAD')"
          @click.stop="emit('edit', lead)"
        >
          <span class="i-lucide-pencil size-3.5" />
        </button>
        <span class="flex-1" />
        <span class="flex items-center gap-1" :class="due.tone">
          <span class="rounded-full size-1.5 bg-current" />
          {{ due.label }}
        </span>
        <span
          v-if="lead.unread"
          class="min-w-[18px] px-1 text-center text-[11px] font-semibold leading-[18px] text-white rounded-full bg-n-brand"
          :title="t('KANBAN.UNREAD', { count: lead.unread })"
        >
          {{ lead.unread }}
        </span>
      </div>
    </div>
  </article>
</template>

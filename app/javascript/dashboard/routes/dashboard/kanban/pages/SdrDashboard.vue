<script setup>
import { ref, computed, watch, onMounted } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import CloseLeadModal from '../components/CloseLeadModal.vue';
import ConversationAPI from 'dashboard/api/inbox/conversation';
import { sdrAPI, leadsAPI, apiError } from 'dashboard/api/kanban';
import { SDR_PERIODS } from '../constants';
import { formatDate, formatDuration, secondsSince } from '../helpers';

// Tela do SDR (D67–D69): fila de qualificação + métricas do período.
const { t } = useI18n();
const router = useRouter();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const pipelines = useMapGetter('kanbanPipelines/getPipelines');
const currentUserId = useMapGetter('getCurrentUserID');

const filters = ref({ pipeline_id: '', assignee: 'me', days: 7 });
const queue = ref([]);
const queueCount = ref(0);
const metrics = ref(null);
const loading = ref(true);
const error = ref('');
const busyLeadId = ref(null);
const closeLeadModal = ref(null);

const pipelineOptions = computed(() => [
  { value: '', label: t('SDR.ALL_PIPELINES') },
  ...pipelines.value.map(p => ({ value: p.id, label: p.name })),
]);
const assigneeOptions = computed(() => [
  { value: 'me', label: t('SDR.ASSIGNEE.ME') },
  { value: 'unassigned', label: t('SDR.ASSIGNEE.UNASSIGNED') },
  { value: 'all', label: t('SDR.ASSIGNEE.ALL') },
  ...agents.value
    .filter(a => a.id !== currentUserId.value)
    .map(a => ({ value: String(a.id), label: a.name })),
]);

const percent = rate =>
  rate === null || rate === undefined ? '—' : `${Math.round(rate * 100)}%`;

const cards = computed(() => {
  const totals = metrics.value?.totals || {};
  return [
    { key: 'RECEIVED', value: totals.received ?? 0, icon: 'i-lucide-inbox' },
    {
      key: 'QUALIFIED',
      value: totals.qualified ?? 0,
      icon: 'i-lucide-badge-check',
    },
    {
      key: 'DISQUALIFIED',
      value: totals.disqualified ?? 0,
      icon: 'i-lucide-circle-x',
    },
    {
      key: 'RATE',
      value: percent(totals.qualification_rate),
      icon: 'i-lucide-percent',
    },
    {
      key: 'FIRST_RESPONSE',
      value: formatDuration(totals.avg_first_response_seconds),
      icon: 'i-lucide-timer',
    },
    { key: 'IN_QUEUE', value: totals.in_queue ?? 0, icon: 'i-lucide-users' },
  ];
});

// Quem está sem responsável aparece por último na tabela.
const agentRows = computed(() =>
  [...(metrics.value?.agents || [])].sort((a, b) => {
    if (!a.agent) return 1;
    if (!b.agent) return -1;
    return b.received + b.in_queue - (a.received + a.in_queue);
  })
);

const pipelineParam = () =>
  filters.value.pipeline_id ? { pipeline_id: filters.value.pipeline_id } : {};

let requestSeq = 0;
const load = async () => {
  requestSeq += 1;
  const seq = requestSeq;
  try {
    const [queueResponse, metricsResponse] = await Promise.all([
      sdrAPI.queue({ ...pipelineParam(), assignee: filters.value.assignee }),
      sdrAPI.metrics({ ...pipelineParam(), days: filters.value.days }),
    ]);
    if (seq !== requestSeq) return;
    queue.value = queueResponse.data.payload || [];
    queueCount.value = queueResponse.data.meta?.count || 0;
    metrics.value = metricsResponse.data;
    error.value = '';
  } catch (e) {
    if (seq !== requestSeq) return;
    error.value = apiError(e, t('SDR.LOAD_ERROR'));
  } finally {
    if (seq === requestSeq) loading.value = false;
  }
};

const waitingLabel = lead =>
  lead.waiting_since
    ? t('SDR.QUEUE.WAITING', {
        time: formatDuration(secondsSince(lead.waiting_since)),
      })
    : t('SDR.QUEUE.ANSWERED');

const openLead = lead => {
  if (lead.conversation_id) {
    router.push({
      name: 'inbox_conversation',
      params: { conversation_id: lead.conversation_id },
    });
  } else if (lead.contact?.id) {
    router.push({
      name: 'contacts_edit',
      params: { contactId: lead.contact.id },
    });
  }
};

const runAction = async (lead, request, successKey) => {
  busyLeadId.value = lead.id;
  try {
    await request();
    useAlert(t(successKey));
    await load();
  } catch (e) {
    useAlert(apiError(e, t('SDR.ACTION_ERROR')));
  } finally {
    busyLeadId.value = null;
  }
};

const qualify = lead =>
  runAction(lead, () => leadsAPI.qualify(lead.id), 'SDR.QUEUE.QUALIFIED');

// Assumir o lead também assume a conversa: o lead acompanha o responsável da
// conversa, então só mudar o lead seria desfeito na próxima atribuição.
const takeOver = lead =>
  runAction(
    lead,
    async () => {
      if (lead.conversation_id) {
        await ConversationAPI.assignAgent({
          conversationId: lead.conversation_id,
          agentId: currentUserId.value,
        });
      }
      await leadsAPI.update(lead.id, {
        lead: { assignee_id: currentUserId.value },
      });
    },
    'SDR.QUEUE.TAKEN'
  );

const disqualify = async lead => {
  const outcome = await closeLeadModal.value.open(lead, { onlyLost: true });
  if (outcome === 'closed') {
    useAlert(t('SDR.QUEUE.DISQUALIFIED'));
    load();
  }
};

watch(filters, load, { deep: true });

onMounted(() => {
  if (!agents.value.length) store.dispatch('agents/get');
  if (!pipelines.value.length) store.dispatch('kanbanPipelines/get');
  load();
});
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <header
      class="flex flex-wrap items-center gap-2 px-5 py-3 border-b border-n-weak"
    >
      <div class="flex flex-col mr-auto min-w-0">
        <h1 class="text-base font-medium truncate text-n-slate-12">
          {{ t('SDR.TITLE') }}
        </h1>
        <span class="text-xs text-n-slate-11">{{ t('SDR.SUBTITLE') }}</span>
      </div>
      <Select
        v-model="filters.pipeline_id"
        :options="pipelineOptions"
        :aria-label="t('SDR.ALL_PIPELINES')"
      />
      <Select
        v-model="filters.assignee"
        :options="assigneeOptions"
        :aria-label="t('SDR.ASSIGNEE.LABEL')"
      />
      <div
        class="flex p-0.5 rounded-lg bg-n-alpha-1"
        role="group"
        :aria-label="t('SDR.PERIOD.LABEL')"
      >
        <button
          v-for="days in SDR_PERIODS"
          :key="days"
          type="button"
          class="px-3 py-1.5 text-xs rounded-md"
          :class="
            filters.days === days
              ? 'bg-n-solid-1 text-n-slate-12 shadow-sm'
              : 'text-n-slate-11 hover:text-n-slate-12'
          "
          :aria-pressed="filters.days === days"
          @click="filters.days = days"
        >
          {{ t(`SDR.PERIOD.DAYS_${days}`) }}
        </button>
      </div>
    </header>

    <div v-if="loading" class="p-6 text-sm text-n-slate-11">
      {{ t('KANBAN.LOADING') }}
    </div>
    <div v-else-if="error" class="p-6 text-sm text-n-ruby-11">
      {{ error }}
      <button class="ml-2 underline" @click="load">
        {{ t('KANBAN.RETRY') }}
      </button>
    </div>

    <div v-else class="flex flex-col flex-1 min-h-0 gap-4 p-4 overflow-y-auto">
      <section class="grid grid-cols-2 gap-3 md:grid-cols-3 xl:grid-cols-6">
        <div
          v-for="card in cards"
          :key="card.key"
          class="flex flex-col gap-1 p-3 rounded-lg bg-n-solid-2 outline outline-1 outline-n-weak"
        >
          <span class="flex items-center gap-1.5 text-xs text-n-slate-11">
            <span :class="card.icon" class="size-3.5" />
            {{ t(`SDR.METRICS.${card.key}`) }}
          </span>
          <span class="text-xl font-semibold text-n-slate-12">
            {{ card.value }}
          </span>
        </div>
      </section>

      <section class="flex flex-col gap-2">
        <h2 class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('SDR.QUEUE.TITLE', { count: queueCount }) }}
        </h2>
        <p
          v-if="!queue.length"
          class="py-8 mb-0 text-sm text-center rounded-lg text-n-slate-11 bg-n-alpha-1"
        >
          {{ t('SDR.QUEUE.EMPTY') }}
        </p>
        <ul v-else class="flex flex-col gap-2 mb-0">
          <li
            v-for="lead in queue"
            :key="lead.id"
            class="flex flex-wrap items-center gap-3 p-3 rounded-lg bg-n-solid-2 outline outline-1 outline-n-weak"
          >
            <button
              type="button"
              class="flex items-center flex-1 min-w-[14rem] gap-3 text-start"
              @click="openLead(lead)"
            >
              <Avatar
                :name="lead.contact?.name || '—'"
                :src="lead.contact?.thumbnail || ''"
                :size="32"
                rounded-full
              />
              <span class="flex flex-col min-w-0">
                <span class="text-sm font-medium truncate text-n-slate-12">
                  {{ lead.contact?.name || '—' }}
                  <span
                    v-if="lead.unread"
                    class="ms-1 px-1.5 rounded-full text-[11px] font-semibold text-white bg-n-brand"
                  >
                    {{ lead.unread }}
                  </span>
                </span>
                <span class="text-xs truncate text-n-slate-11">
                  {{ lead.title }} · {{ lead.inbox?.name || '—' }} ·
                  {{ formatDate(lead.created_at) }}
                </span>
              </span>
            </button>
            <span
              class="px-2 py-0.5 text-xs rounded-full text-n-slate-12"
              :style="{ backgroundColor: `${lead.stage.color}33` }"
            >
              {{ lead.stage.name }}
            </span>
            <span
              class="text-xs w-36"
              :class="
                lead.waiting_since ? 'text-n-amber-11' : 'text-n-slate-11'
              "
            >
              {{ waitingLabel(lead) }}
            </span>
            <span class="w-32 text-xs truncate text-n-slate-11">
              {{ lead.assignee?.name || t('SDR.ASSIGNEE.UNASSIGNED') }}
            </span>
            <div class="flex items-center gap-1">
              <Button
                v-if="!lead.assignee"
                size="sm"
                variant="faded"
                color="slate"
                :label="t('SDR.QUEUE.TAKE')"
                :disabled="busyLeadId === lead.id"
                @click="takeOver(lead)"
              />
              <Button
                size="sm"
                color="teal"
                icon="i-lucide-badge-check"
                :label="t('SDR.QUEUE.QUALIFY')"
                :disabled="busyLeadId === lead.id"
                @click="qualify(lead)"
              />
              <Button
                size="sm"
                variant="ghost"
                color="ruby"
                icon="i-lucide-circle-x"
                :title="t('SDR.QUEUE.DISQUALIFY')"
                :aria-label="t('SDR.QUEUE.DISQUALIFY')"
                :disabled="busyLeadId === lead.id"
                @click="disqualify(lead)"
              />
            </div>
          </li>
        </ul>
      </section>

      <section class="flex flex-col gap-2">
        <h2 class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('SDR.AGENTS.TITLE') }}
        </h2>
        <div
          class="overflow-x-auto rounded-lg outline outline-1 outline-n-weak"
        >
          <table class="w-full text-sm">
            <thead class="text-xs text-n-slate-11 bg-n-alpha-1">
              <tr>
                <th class="px-3 py-2 font-normal text-start">
                  {{ t('SDR.AGENTS.AGENT') }}
                </th>
                <th
                  v-for="key in [
                    'RECEIVED',
                    'QUALIFIED',
                    'DISQUALIFIED',
                    'RATE',
                    'FIRST_RESPONSE',
                    'IN_QUEUE',
                  ]"
                  :key="key"
                  class="px-3 py-2 font-normal text-end"
                >
                  {{ t(`SDR.METRICS.${key}`) }}
                </th>
              </tr>
            </thead>
            <tbody>
              <tr v-if="!agentRows.length">
                <td colspan="7" class="px-3 py-4 text-center text-n-slate-11">
                  {{ t('SDR.AGENTS.EMPTY') }}
                </td>
              </tr>
              <tr
                v-for="row in agentRows"
                :key="row.agent?.id || 'none'"
                class="border-t border-n-weak text-n-slate-12"
              >
                <td class="px-3 py-2">
                  {{ row.agent?.name || t('SDR.ASSIGNEE.UNASSIGNED') }}
                </td>
                <td class="px-3 py-2 text-end">{{ row.received }}</td>
                <td class="px-3 py-2 text-end">{{ row.qualified }}</td>
                <td class="px-3 py-2 text-end">{{ row.disqualified }}</td>
                <td class="px-3 py-2 text-end">
                  {{ percent(row.qualification_rate) }}
                </td>
                <td class="px-3 py-2 text-end">
                  {{ formatDuration(row.avg_first_response_seconds) }}
                </td>
                <td class="px-3 py-2 text-end">{{ row.in_queue }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>
    </div>

    <CloseLeadModal ref="closeLeadModal" />
  </div>
</template>

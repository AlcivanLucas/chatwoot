<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Button from 'dashboard/components-next/button/Button.vue';
import VialogAPI from 'dashboard/api/integrations/vialog';
import VialogEncomendaModal from './VialogEncomendaModal.vue';

// Seção "Encomendas" do painel da conversa. Só é montada quando o app ViaLog
// está ativo na conta (ver ContactPanel.vue).
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
});

const { t } = useI18n();
const itens = ref([]);
const total = ref(0);
const pagina = ref(1);
const loading = ref(false);
const error = ref('');
const editing = ref(null);

const STATUS_CLASS = {
  ENTREGUE: 'bg-n-teal-3 text-n-teal-11',
  CANCELADA: 'bg-n-ruby-3 text-n-ruby-11',
  DEVOLVIDA: 'bg-n-ruby-3 text-n-ruby-11',
};

const statusLabel = status =>
  status
    .toLowerCase()
    .replace(/_/g, ' ')
    .replace(/^./, c => c.toUpperCase());

const formatDate = iso => new Date(iso).toLocaleDateString('pt-BR');

const titulo = e => [`#${e.codigo}`, e.etiqueta].filter(Boolean).join(' · ');
const pessoa = e =>
  `${e.papel === 'DESTINATARIO' ? t('VIALOG.ROLE_RECIPIENT') : t('VIALOG.ROLE_CUSTOMER')} · ${e.destinatarioNome}`;
const rota = e =>
  `${[e.origem, e.destino].filter(Boolean).join(' → ')} · ${formatDate(e.criadoEm)}`;

const load = async (page = 1) => {
  loading.value = true;
  error.value = '';
  try {
    const { data } = await VialogAPI.getEncomendas(props.conversationId, page);
    itens.value = page === 1 ? data.itens : [...itens.value, ...data.itens];
    total.value = data.total;
    pagina.value = page;
  } catch (e) {
    error.value = e?.response?.data?.error || t('VIALOG.ERROR');
  } finally {
    loading.value = false;
  }
};

const message = encomenda =>
  t('VIALOG.MESSAGE', {
    codigo: encomenda.codigo,
    link: encomenda.linkRastreio,
  });

const insertLink = encomenda =>
  emitter.emit(BUS_EVENTS.INSERT_INTO_RICH_EDITOR, message(encomenda));

const copyLink = async encomenda => {
  try {
    await copyTextToClipboard(encomenda.linkRastreio);
    useAlert(t('VIALOG.COPIED'));
  } catch {
    useAlert(t('VIALOG.COPY_FAILED'));
  }
};

watch(
  () => props.conversationId,
  () => {
    editing.value = null;
    load(1);
  },
  { immediate: true }
);
</script>

<template>
  <div class="flex flex-col gap-2 px-4 pb-3">
    <p v-if="loading && !itens.length" class="text-sm text-n-slate-11">
      {{ t('VIALOG.LOADING') }}
    </p>
    <div v-else-if="error" class="flex items-center gap-2 text-sm">
      <span class="text-n-ruby-11">{{ error }}</span>
      <Button link xs :label="t('VIALOG.RETRY')" @click="load(1)" />
    </div>
    <p v-else-if="!itens.length" class="text-sm text-n-slate-11">
      {{ t('VIALOG.EMPTY') }}
    </p>

    <article
      v-for="encomenda in itens"
      :key="encomenda.codigo"
      class="flex flex-col gap-1.5 p-3 border rounded-lg border-n-weak bg-n-solid-2"
    >
      <div class="flex items-center justify-between gap-2">
        <span class="text-sm font-medium text-n-slate-12">
          {{ titulo(encomenda) }}
        </span>
        <span
          class="px-1.5 py-0.5 text-xs rounded-md"
          :class="
            STATUS_CLASS[encomenda.statusEntrega] ||
            'bg-n-amber-3 text-n-amber-11'
          "
        >
          {{ statusLabel(encomenda.statusEntrega) }}
        </span>
      </div>
      <span class="text-xs text-n-slate-11">{{ pessoa(encomenda) }}</span>
      <span class="text-xs text-n-slate-11">{{ rota(encomenda) }}</span>
      <div class="flex flex-wrap gap-1.5 pt-1">
        <Button
          xs
          slate
          faded
          icon="i-lucide-pencil"
          :label="t('VIALOG.EDIT.BUTTON')"
          @click="editing = encomenda.codigo"
        />
        <Button
          xs
          icon="i-lucide-send"
          :label="t('VIALOG.INSERT')"
          @click="insertLink(encomenda)"
        />
        <Button
          xs
          slate
          faded
          icon="i-lucide-copy"
          :label="t('VIALOG.COPY')"
          @click="copyLink(encomenda)"
        />
        <a
          :href="encomenda.linkRastreio"
          target="_blank"
          rel="noopener noreferrer"
          class="inline-flex items-center gap-1 px-2 text-xs rounded-lg h-6 text-n-slate-12 hover:bg-n-alpha-2"
        >
          <span class="i-lucide-external-link size-3.5" />
          {{ t('VIALOG.OPEN') }}
        </a>
      </div>
    </article>

    <Button
      v-if="itens.length < total"
      link
      xs
      :is-loading="loading"
      :label="t('VIALOG.MORE', { count: total - itens.length })"
      @click="load(pagina + 1)"
    />

    <VialogEncomendaModal
      v-if="editing"
      :conversation-id="conversationId"
      :codigo="editing"
      @close="editing = null"
      @saved="load(1)"
    />
  </div>
</template>

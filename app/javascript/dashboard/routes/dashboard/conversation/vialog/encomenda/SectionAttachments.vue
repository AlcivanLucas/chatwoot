<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';

defineProps({
  error: { type: String, default: '' },
});

const MAX_FILES = 5;
const MAX_SIZE = 10 * 1024 * 1024;

const form = defineModel('form', { type: Object, required: true });
// Arquivos escolhidos; só são enviados ao salvar.
const files = defineModel('files', { type: Array, required: true });
const { t } = useI18n();
const input = ref(null);

const addFiles = event => {
  const chosen = Array.from(event.target.files);
  const accepted = chosen.filter(file => file.size <= MAX_SIZE);
  // O limite conta os anexos que a encomenda já tem.
  const room = Math.max(0, MAX_FILES - form.value.anexos.length);
  const next = [...files.value, ...accepted].slice(0, room);
  if (next.length < files.value.length + chosen.length) {
    useAlert(t('VIALOG.EDIT.ATTACHMENT_LIMIT'));
  }
  files.value = next;
  event.target.value = '';
};
</script>

<template>
  <section class="flex flex-col items-start gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.ATTACHMENTS') }}
    </h4>
    <div
      v-for="(url, index) in form.anexos"
      :key="url"
      class="flex items-center gap-2 text-sm"
    >
      <a
        :href="url"
        target="_blank"
        rel="noopener noreferrer"
        class="text-n-blue-11"
      >
        {{ t('VIALOG.EDIT.ATTACHMENT', { number: index + 1 }) }}
      </a>
      <Button
        link
        xs
        ruby
        type="button"
        :label="t('VIALOG.EDIT.REMOVE')"
        @click="form.anexos.splice(index, 1)"
      />
    </div>
    <div
      v-for="(file, index) in files"
      :key="`${file.name}-${index}`"
      class="flex items-center gap-2 text-sm"
    >
      <span class="text-n-slate-12">{{ file.name }}</span>
      <Button
        link
        xs
        ruby
        type="button"
        :label="t('VIALOG.EDIT.REMOVE')"
        @click="files = files.filter((_, i) => i !== index)"
      />
    </div>
    <input
      ref="input"
      type="file"
      class="hidden"
      multiple
      accept="image/jpeg,image/png,image/webp,image/gif,application/pdf"
      @change="addFiles"
    />
    <Button
      sm
      slate
      faded
      type="button"
      icon="i-lucide-paperclip"
      :label="t('VIALOG.EDIT.ADD_ATTACHMENT')"
      @click="input.click()"
    />
    <p v-if="error" class="mb-0 text-xs text-n-ruby-11">{{ error }}</p>
  </section>
</template>

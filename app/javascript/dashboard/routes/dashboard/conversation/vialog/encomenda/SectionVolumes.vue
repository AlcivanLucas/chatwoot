<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CheckField from './CheckField.vue';
import { hasUnitValues, newItem, subtotal, totalVolumes } from './payload';

const props = defineProps({
  errors: { type: Object, required: true },
  suggestions: { type: Array, default: () => [] },
});

const form = defineModel('form', { type: Object, required: true });
const { t } = useI18n();

const computedValue = computed(() => hasUnitValues(form.value.itens));
const typeSuggestions = computed(() =>
  props.suggestions.filter(s => s.value !== 'OUTRO').map(s => s.label)
);

const toggleNoFreight = value => {
  form.value.naoCobraFrete = value;
  if (value) form.value.valorFrete = '';
};
</script>

<template>
  <section class="flex flex-col gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.VOLUMES') }}
    </h4>
    <datalist id="vialog-tipos">
      <option v-for="tipo in typeSuggestions" :key="tipo" :value="tipo" />
    </datalist>
    <div
      v-for="(item, index) in form.itens"
      :key="item.id"
      class="grid items-end gap-2 grid-cols-[5rem_1fr_7rem_auto]"
    >
      <Input
        v-model="item.quantidade"
        size="sm"
        type="number"
        min="1"
        :label="t('VIALOG.EDIT.QUANTITY')"
      />
      <Input
        v-model="item.tipo"
        size="sm"
        list="vialog-tipos"
        autocomplete="off"
        :label="t('VIALOG.EDIT.ITEM_TYPE')"
      />
      <Input
        v-model="item.valorUnitario"
        size="sm"
        type="number"
        step="0.01"
        :label="t('VIALOG.EDIT.UNIT_VALUE')"
      />
      <Button
        ghost
        slate
        sm
        type="button"
        icon="i-lucide-trash-2"
        :aria-label="t('VIALOG.EDIT.REMOVE')"
        :disabled="form.itens.length === 1"
        @click="form.itens.splice(index, 1)"
      />
    </div>
    <p v-if="errors.itens" class="mb-0 text-xs text-n-ruby-11">
      {{ errors.itens }}
    </p>
    <div class="flex items-center justify-between gap-2">
      <Button
        link
        xs
        type="button"
        icon="i-lucide-plus"
        :label="t('VIALOG.EDIT.ADD_ITEM')"
        @click="form.itens.push(newItem())"
      />
      <span class="text-xs text-n-slate-11">
        {{ t('VIALOG.EDIT.TOTAL', { count: totalVolumes(form.itens) }) }}
      </span>
    </div>
    <CheckField
      v-model="form.ocultarQuantidadeVolumesEtiqueta"
      :label="t('VIALOG.EDIT.HIDE_QUANTITY')"
    />
    <div class="grid gap-2 sm:grid-cols-2">
      <Input
        :model-value="computedValue ? subtotal(form) : form.valorMercadoria"
        size="sm"
        type="number"
        step="0.01"
        :label="t('VIALOG.EDIT.GOODS_VALUE')"
        :disabled="computedValue"
        :message="errors.valorMercadoria"
        :message-type="errors.valorMercadoria ? 'error' : 'info'"
        @update:model-value="form.valorMercadoria = $event"
      />
      <Input
        v-model="form.valorFrete"
        size="sm"
        type="number"
        step="0.01"
        :label="t('VIALOG.EDIT.FREIGHT_VALUE')"
        :disabled="form.naoCobraFrete"
        :message="errors.valorFrete"
        :message-type="errors.valorFrete ? 'error' : 'info'"
      />
    </div>
    <CheckField
      :model-value="form.naoCobraFrete"
      :label="t('VIALOG.EDIT.NO_FREIGHT')"
      @update:model-value="toggleNoFreight"
    />
  </section>
</template>

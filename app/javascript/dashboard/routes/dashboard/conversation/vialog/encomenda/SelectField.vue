<script setup>
import Select from 'dashboard/components-next/select/Select.vue';

defineProps({
  label: { type: String, required: true },
  options: { type: Array, required: true },
  placeholder: { type: String, default: '' },
  error: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
});

const model = defineModel({ type: String, default: '' });
</script>

<template>
  <div class="flex flex-col min-w-0 gap-1">
    <span class="text-heading-3 text-n-slate-12">{{ label }}</span>
    <Select
      v-model="model"
      class="!w-full [&>select]:w-full"
      :options="options"
      :placeholder="placeholder"
      :disabled="disabled"
      :aria-label="label"
      :error="error"
    />
    <span v-if="error" class="text-xs text-n-ruby-11">{{ error }}</span>
  </div>
</template>

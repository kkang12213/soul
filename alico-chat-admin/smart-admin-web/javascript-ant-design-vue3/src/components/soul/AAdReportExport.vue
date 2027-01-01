<template>
  <a-button type="primary" :disabled="disabled" @click="$emit('export')">{{ label }}</a-button>
</template>
<script setup>
defineProps({
  disabled: { type: Boolean, default: false },
  label: { type: String, default: '导出 CSV' },
});
defineEmits(['export']);
</script>

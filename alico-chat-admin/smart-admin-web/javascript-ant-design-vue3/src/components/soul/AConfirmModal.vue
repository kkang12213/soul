<template>
  <a-modal
    :open="open"
    :title="title"
    :ok-text="okText"
    :cancel-text="cancelText"
    :confirm-loading="loading"
    :ok-button-props="{ danger }"
    @ok="$emit('confirm')"
    @cancel="$emit('update:open', false)"
  >
    <p class="a-confirm-body">{{ content }}</p>
    <p v-if="hint" class="a-confirm-hint">{{ hint }}</p>
    <slot />
  </a-modal>
</template>
<script setup>
defineProps({
  open: { type: Boolean, default: false },
  title: { type: String, default: '确认操作' },
  content: { type: String, default: '' },
  hint: { type: String, default: '' },
  okText: { type: String, default: '确认' },
  cancelText: { type: String, default: '取消' },
  loading: { type: Boolean, default: false },
  danger: { type: Boolean, default: false },
});
defineEmits(['update:open', 'confirm']);
</script>
<style scoped>
.a-confirm-body {
  color: #1f1b2d;
  margin-bottom: 8px;
}
.a-confirm-hint {
  color: #8a8699;
  font-size: 13px;
  margin: 0;
}
</style>

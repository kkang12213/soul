<template>
  <a-drawer
    :open="open"
    :title="title"
    :width="width"
    placement="right"
    class="a-detail-drawer"
    @update:open="$emit('update:open', $event)"
  >
    <a-spin :spinning="loading">
      <slot />
    </a-spin>
    <template v-if="$slots.footer" #footer>
      <slot name="footer" />
    </template>
  </a-drawer>
</template>
<script setup>
defineProps({
  open: { type: Boolean, default: false },
  title: { type: String, default: '详情' },
  width: { type: [Number, String], default: 720 },
  loading: { type: Boolean, default: false },
});
defineEmits(['update:open']);
</script>

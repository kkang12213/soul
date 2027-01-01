<template>
  <a-card>
    <APageHeader title="组件演示" subtitle="体验状态标签和确认弹窗，操作只在本页生效。" />
    <a-space wrap>
      <AStatusTag :status="enabled ? '已启用' : '已停用'" :map="states" />
      <a-button type="primary" @click="open = true">{{ enabled ? '停用示例' : '启用示例' }}</a-button>
      <a-button @click="enabled = false">重置示例</a-button>
    </a-space>
    <AConfirmModal v-model:open="open" title="切换示例状态" :content="enabled ? '确认停用示例？' : '确认启用示例？'" @confirm="toggle" />
  </a-card>
</template>

<script setup>
import { ref } from 'vue';
import { APageHeader, AStatusTag, AConfirmModal } from '/@/components/soul';

const states = { 已启用: { color: 'success' }, 已停用: { color: 'default' } };
const enabled = ref(false);
const open = ref(false);

function toggle() {
  enabled.value = !enabled.value;
  open.value = false;
}
</script>

<template>
  <div class="soul-ops-page">
    <APageHeader title="短信记录" subtitle="最近发送请求。已受理仅表示平台接单。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <a-alert message="最近 100 次发送请求。已受理仅表示平台接单，不代表手机已收到。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="时间" data-index="created" />
        <a-table-column title="手机号" data-index="masked" />
        <a-table-column title="阿里云状态">
          <template #default="{ record }">{{ record.state === 'accepted' ? '已受理' : '未确认' }}</template>
        </a-table-column>
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, AListCapNotice, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.sms || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>

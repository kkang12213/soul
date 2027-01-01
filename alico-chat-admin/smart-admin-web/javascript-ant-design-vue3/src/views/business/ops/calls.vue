<template>
  <div class="soul-ops-page">
    <APageHeader title="通话记录" subtitle="主被叫、模式、状态与接通时长。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="发起时间" data-index="started" />
        <a-table-column title="主叫 ID" data-index="caller" />
        <a-table-column title="被叫 ID" data-index="callee" />
        <a-table-column title="类型">
          <template #default="{ record }">{{ pushTypes[record.mode] || record.mode }}</template>
        </a-table-column>
        <a-table-column title="状态">
          <template #default="{ record }">{{ states[record.state] || record.state }}</template>
        </a-table-column>
        <a-table-column title="接通时长（秒）" data-index="seconds" />
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, AListCapNotice, ADataTable } from '/@/components/soul';
import { useLocalShopSummary, pushTypes, states } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.calls || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>

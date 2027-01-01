<template>
  <div class="soul-ops-page">
    <APageHeader title="资料查询" subtitle="现有资料列表入口。是否独立菜单仍待确认，当前保持可达。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <a-alert message="资料查询独立性待产品确认；本页沿用现有 summary.profiles，未新增独立行为。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="uid" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="用户 ID" data-index="uid" />
        <a-table-column title="昵称" data-index="nickname" />
        <a-table-column title="城市" data-index="city" />
        <a-table-column title="年龄" data-index="age" />
        <a-table-column title="身高（厘米）" data-index="height" />
        <a-table-column title="职业" data-index="profession" />
        <a-table-column title="体重（公斤）" data-index="weight" />
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.profiles || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>

<template>
  <div class="soul-ops-page">
    <APageHeader title="金币配置" subtitle="仅本地模拟。初始金币仅限新钱包，签到至少 1 金币。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <a-alert message="模拟元价填 0 下架，最高 100000。渠道在功能配置中管理。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="rule" :loading="loading" :data-source="data.rules || []" :pagination="false">
        <a-table-column title="项目" data-index="title" />
        <a-table-column title="数值">
          <template #default="{ record }">
            <a-input-number
              v-model:value="record.draft"
              :precision="0"
              :min="['local.daily','local.member'].includes(record.rule) ? 1 : 0"
              :max="100000"
            />
          </template>
        </a-table-column>
        <a-table-column title="操作">
          <template #default="{ record }">
            <a-button :disabled="record.draft == null || record.draft === Number(record.amount)" @click="saveRule(record)">保存</a-button>
          </template>
        </a-table-column>
      </ADataTable>
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const { data, loading, error, load, saveRule } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>

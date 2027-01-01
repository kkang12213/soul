<template>
  <div class="soul-ops-page">
    <APageHeader title="动态管理" subtitle="下架或恢复展示。当前为 summary 最近列表。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="200" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="data.posts || []" :pagination="false">
        <a-table-column title="动态 ID" data-index="id" />
        <a-table-column title="发布者" data-index="uid" />
        <a-table-column title="正文" data-index="content" />
        <a-table-column title="可见性">
          <template #default="{ record }">
            <a-space>
              <AStatusTag :status="record.hidden ? 'hidden' : 'shown'" :map="statusMap" />
              <a-button @click="save({ postId: record.id, enabled: record.hidden ? 1 : 0 })">
                {{ record.hidden ? '恢复展示' : '下架动态' }}
              </a-button>
            </a-space>
          </template>
        </a-table-column>
      </ADataTable>
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader, AListCapNotice, AStatusTag, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const statusMap = { shown: { color: 'success', label: '展示中' }, hidden: { color: 'default', label: '已下架' } };
const { data, loading, error, load, save } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>

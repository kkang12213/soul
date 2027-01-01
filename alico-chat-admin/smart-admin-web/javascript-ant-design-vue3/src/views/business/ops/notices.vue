<template>
  <div class="soul-ops-page">
    <APageHeader title="系统公告" subtitle="发布或撤下本地公告。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <AFilterBar :show-query="false" :show-reset="false">
      <a-input v-model:value="notice" :disabled="publishing" :maxlength="300" placeholder="填写本地公告" style="min-width:280px;flex:1" />
      <template #actions>
        <a-button type="primary" :loading="publishing" :disabled="!notice.trim()" @click="publishNotice">发布公告</a-button>
      </template>
    </AFilterBar>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="data.notices || []" :pagination="false">
        <a-table-column title="内容" data-index="body" />
        <a-table-column title="状态">
          <template #default="{ record }">
            <AStatusTag :status="record.active ? 'on' : 'off'" :map="{ on: { color: 'success', label: '展示中' }, off: { color: 'default', label: '已撤下' } }" />
          </template>
        </a-table-column>
        <a-table-column title="操作">
          <template #default="{ record }">
            <a-button v-if="record.active" @click="save({ noticeId: record.id })">撤下</a-button>
            <span v-else class="muted">已撤下</span>
          </template>
        </a-table-column>
      </ADataTable>
  </div>
</template>
<script setup>
import { onMounted, ref } from 'vue';
import { APageHeader, AListCapNotice, AFilterBar, AStatusTag, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const notice = ref('');
const publishing = ref(false);
const { data, loading, error, load, save } = useLocalShopSummary();
async function publishNotice() {
  if (publishing.value || !notice.value.trim()) return;
  publishing.value = true;
  try {
    await save({ notice: notice.value });
    notice.value = '';
  } finally {
    publishing.value = false;
  }
}
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
.soul-metrics { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-bottom:12px; }
.soul-metric { background:#fff; border:1px solid #eeeaf5; border-radius:14px; padding:14px 16px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
.soul-metric .lbl { color:#8a8699; font-size:12px; }
.soul-metric .num { font-size:28px; font-weight:700; color:#1f1b2d; line-height:1.2; margin-top:4px; }
.soul-metric.warn .num { color:#f5a524; }
.soul-metric.ok .num { color:#3bb273; }
.muted { color:#8a8699; font-size:12px; }
</style>

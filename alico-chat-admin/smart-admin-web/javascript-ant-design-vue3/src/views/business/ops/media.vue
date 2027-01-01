<template>
  <div class="soul-ops-page">
    <APageHeader title="图片审核" subtitle="审核头像与动态图，移除后不可恢复。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="60" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <a-empty v-if="!loading && !(data.media || []).length" description="暂无待审图片" />
    <div v-else class="soul-media-list">
      <div v-for="item in data.media || []" :key="item.media" class="soul-media-row">
        <a-image v-if="photos[item.media]" :width="72" :height="72" :src="photos[item.media]" class="soul-media-thumb" />
        <a-button v-else class="soul-media-thumb" @click="preview(item.media)">查看图片</a-button>
        <div class="soul-media-meta">
          <span>ID {{ item.uid }}</span>
          <a-tag :color="item.target === 'post' ? 'purple' : 'magenta'">{{ item.target === 'post' ? '动态' : '头像' }}</a-tag>
          <span class="muted">{{ item.posted }}</span>
        </div>
        <a-popconfirm title="移除后不可恢复，确认移除？" @confirm="save({ media: item.media })">
          <a-button danger ghost>移除</a-button>
        </a-popconfirm>
      </div>
    </div>
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader, AListCapNotice } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const { data, photos, loading, error, load, preview, save } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
.soul-media-list { background:#fff; border:1px solid #f0eef4; border-radius:16px; overflow:hidden; }
.soul-media-row { display:flex; align-items:center; gap:12px; padding:12px 16px; border-bottom:1px solid #f0eef4; }
.soul-media-row:last-child { border-bottom:none; }
.soul-media-thumb { border-radius:12px; overflow:hidden; }
.soul-media-meta { flex:1; display:flex; flex-wrap:wrap; gap:8px; align-items:center; }
.muted { color:#8a8699; font-size:12px; }
</style>

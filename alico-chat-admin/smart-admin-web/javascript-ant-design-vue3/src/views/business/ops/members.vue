<template>
  <div class="soul-ops-page">
    <APageHeader title="会员权益" subtitle="查看、延长或取消会员。时间按本机时区显示。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AFilterBar :show-query="true" @query="search" @reset="reset">
      <a-input v-model:value="keyword" allow-clear placeholder="按 uid / 昵称筛选" style="width:280px" @pressEnter="search" />
      <a-select v-model:value="active" allow-clear placeholder="会员状态" style="width:180px" :options="activeOptions" />
    </AFilterBar>
    <a-alert message="按服务端分页查询。客户端刷新后生效。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <a-spin :spinning="loading">
      <a-empty v-if="!loading && !error && !items.length" description="暂无会员数据" />
      <div v-else class="soul-member-list">
        <div v-for="item in items" :key="item.uid" class="soul-member-row">
          <img v-if="item.avatarUrl" class="soul-member-avatar" :src="item.avatarUrl" alt="" />
          <div v-else class="soul-member-avatar soul-member-fallback"></div>
          <div class="soul-member-info">
            <div class="nm">{{ item.nickname }} · ID {{ item.uid }}</div>
            <AStatusTag :status="item.active ? 'active' : 'inactive'" :map="memberMap" />
          </div>
          <a-space wrap>
            <a-date-picker v-model:value="item.date" show-time value-format="X" />
            <a-button :disabled="!item.date" @click="saveMember({ uid: item.uid, expiry: Number(item.date) })">保存有效期</a-button>
            <a-popconfirm title="确认取消该用户会员？" @confirm="saveMember({ uid: item.uid, expiry: 0 })">
              <a-button danger :disabled="!item.active">取消会员</a-button>
            </a-popconfirm>
          </a-space>
        </div>
      </div>
    </a-spin>
    <div class="soul-pager">
      <a-pagination
        :current="page"
        :page-size="pageSize"
        :total="total"
        :show-size-changer="true"
        :page-size-options="['20', '50', '100']"
        :show-total="(n) => '共 ' + n + ' 人'"
        @change="onPage"
      />
    </div>
  </div>
</template>
<script setup>
import { onMounted, ref } from 'vue';
import { message } from 'ant-design-vue';
import { APageHeader, AFilterBar, AStatusTag } from '/@/components/soul';
import { getRequest, postRequest } from '/@/lib/axios.js';
import { localAvatar } from '/@/views/business/user/local-avatar';

const memberMap = { active: { color: 'gold', label: '有效会员' }, inactive: { color: 'default', label: '未开通或已过期' } };
const activeOptions = [
  { label: '有效会员', value: 1 },
  { label: '未开通或已过期', value: 0 },
];
const keyword = ref('');
const active = ref(undefined);
const page = ref(1);
const pageSize = ref(20);
const total = ref(0);
const items = ref([]);
const loading = ref(false);
const error = ref('');

async function avatarUrl(raw) {
  const value = raw || '';
  if (value.startsWith('http') || value.startsWith('data:')) return value;
  try {
    return await localAvatar(value);
  } catch (e) {
    return '';
  }
}

let memberVersion = 0;
async function load() {
  const version = ++memberVersion;
  loading.value = true;
  error.value = '';
  try {
    const params = { page: page.value, pageSize: Math.min(pageSize.value || 20, 100) };
    const q = keyword.value.trim();
    if (q) params.keyword = q;
    if (active.value === 0 || active.value === 1) params.active = active.value;
    const res = await getRequest('/localShop/members', params);
    if (version !== memberVersion) return;
    const data = res.data || {};
    const list = data.items || [];
    await Promise.all(list.map(async (m) => {
      m.date = m.expiry ? String(m.expiry) : undefined;
      m.avatarUrl = await avatarUrl(m.avatar);
    }));
    if (version !== memberVersion) return;
    items.value = list;
    total.value = Number(data.total || 0);
    page.value = Number(data.page || page.value);
    pageSize.value = Number(data.pageSize || pageSize.value);
  } catch (e) {
    if (version !== memberVersion) return;
    total.value = 0;
    items.value = [];
    error.value = e?.data?.msg || e?.msg || '加载失败，请重试';
  } finally {
    if (version === memberVersion) loading.value = false;
  }
}

function search() {
  page.value = 1;
  load();
}

function reset() {
  keyword.value = '';
  active.value = undefined;
  page.value = 1;
  pageSize.value = 20;
  load();
}

function onPage(nextPage, nextSize) {
  page.value = nextPage || 1;
  if (nextSize) pageSize.value = Math.min(Number(nextSize), 100);
  load();
}

async function saveMember(change) {
  try {
    await postRequest('/localShop/change', change);
    message.success('已保存');
    await load();
  } catch (e) {
    message.error(e?.data?.msg || e?.msg || '保存失败');
  }
}

onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
.soul-member-list { background:#fff; border:1px solid #f0eef4; border-radius:16px; overflow:hidden; }
.soul-member-row { display:flex; align-items:center; gap:12px; padding:12px 16px; border-bottom:1px solid #f0eef4; }
.soul-member-row:last-child { border-bottom:none; }
.soul-member-avatar { width:48px; height:48px; border-radius:14px; object-fit:cover; }
.soul-member-fallback { background:#eeeaf5; }
.soul-member-info { flex:1; min-width:0; }
.soul-member-info .nm { font-weight:700; margin-bottom:4px; }
.soul-pager { display:flex; justify-content:flex-end; margin-top:12px; }
</style>

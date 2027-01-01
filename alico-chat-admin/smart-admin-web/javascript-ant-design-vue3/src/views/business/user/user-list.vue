<template>
  <LocalShop v-if="localMode" />
  <div class="soul-user-card">
    <div class="soul-user-card-head">
      <div class="soul-user-card-title">用户列表</div>
      <div class="soul-user-card-count">共 {{ userList.length }} 位用户</div>
    </div>
    <ADataTable :columns="columns" :data-source="userList" :loading="loading" row-key="userId" :pagination="true">
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'userId'">
          {{ record.userId }}
        </template>

        <template v-else-if="column.key === 'avatar'">
          <a-image v-if="record.avatar" class="soul-user-avatar" :src="record.avatar" :width="48" :height="48" />
        </template>

        <template v-else-if="column.key === 'nickname'">
          <a @click="showDetail(record)">{{ record.nickname }}</a>
          <a-tag v-if="record.vip == 1" class="soul-vip-tag">VIP</a-tag>
        </template>
        <template v-else-if="column.key === 'action'">
          <a-button type="primary" @click="openUserDetails(record)">查看</a-button>
        </template>
      </template>
    </ADataTable>
  </div>
  <!--  抽屉-->
  <ADetailDrawer
      width="1000"
      v-model:open="openDetail"
      class="custom-class soul-user-drawer"
      root-class-name="root-class-name"
      title="用户资料"
      @after-open-change="afterOpenChange"
  >
    <div class="soul-drawer-card">
      <div class="soul-drawer-head">
        <a-image v-if="userData.avatar" class="soul-drawer-avatar" :src="userData.avatar" :width="72" :height="72"/>
        <div v-else class="soul-drawer-avatar soul-drawer-fallback"></div>
        <div>
          <div class="soul-drawer-name">
            {{ userData.nickname }}
            <a-tag v-if="userData.vip == 1" class="soul-vip-tag">VIP</a-tag>
          </div>
          <div class="soul-drawer-sub">ID {{ userData.userId }} · 注册时间 {{ registerTime }}</div>
        </div>
      </div>
      <div class="soul-drawer-grid">
        <div><span>ID：</span>{{ userData.userId }}</div>
        <div><span>昵称：</span>{{ userData.nickname }}</div>
        <div><span>性别：</span>{{ gender }}</div>
        <div><span>年龄：</span></div>
        <div><span>邮箱：</span>{{ userData.email || '—' }}</div>
        <div><span>VIP：</span>{{ userData.vip === 1 ? "是" : "否" }}</div>
        <div><span>VIP到期时间：</span>{{ vipExpireTime }}</div>
        <div><span>真人认证：</span>{{ userData.real === 1 ? "是" : (userData.real === 0 ? "否" : "") }}</div>
        <div><span>女神认证：</span>{{ userData.goddess === 1 ? "是" : (userData.goddess === 0 ? "否" : "") }}</div>
        <div><span>注册时间：</span>{{ registerTime }}</div>
      </div>
    </div>
  </ADetailDrawer>
</template>

<script setup>
import LocalShop from "./local-shop.vue";
import { ADataTable, ADetailDrawer } from "/@/components/soul";
import {localMode,localAvatar} from './local-avatar';
import {reactive, ref, onMounted} from 'vue';
import {smartSentry} from "/@/lib/smart-sentry.js";
import {getRequest, postRequest} from "/@/lib/axios.js";
import {useRouter} from "vue-router";
import {useUserStore} from "/@/store/modules/system/user.js";

let router = useRouter();
const store = useUserStore()

function openUserDetails(record) {
  let tagNav = store.tagNav;
  tagNav.forEach((data) => {
    if (data.menuTitle === "用户详情") {
      data.menuQuery = {userId: record.userId}
    }
  })
  router.push({path: '/user/user-details', query: {userId: record.userId}});
}

const columns = [
  {
    title: 'ID',
    dataIndex: 'userId',
    key: 'userId',
  },
  {
    title: '头像',
    dataIndex: 'avatar',
    key: 'avatar',
  },
  {
    title: '昵称',
    dataIndex: 'nickname',
    key: 'nickname',
  },
  {
    title: '操作',
    dataIndex: 'action',
    key: 'action',
  },
];

const loading = ref(false);
const userList = ref([]);
const openDetail = ref(false);
const userData = ref({});
const gender = ref("");
const vipExpireTime = ref("");
const registerTime = ref("");

onMounted(() => {
  queryUserList();
});

function formatTimestamp(timestamp) {
  if (timestamp === 0) {
    vipExpireTime.value = "-"
    return "-"
  }
  // 创建一个新的 Date 对象，并将时间戳乘以 1000 转换为毫秒
  let date = new Date(timestamp * 1000);

  // 获取年、月、日、小时、分钟、秒
  let year = date.getFullYear();
  let month = String(date.getMonth() + 1).padStart(2, '0');
  let day = String(date.getDate()).padStart(2, '0');
  let hours = String(date.getHours()).padStart(2, '0');
  let minutes = String(date.getMinutes()).padStart(2, '0');
  let seconds = String(date.getSeconds()).padStart(2, '0');
  return `${year}-${month}-${day} ${hours}:${minutes}:${seconds}`;
}

function showDetail(user) {
  if (user.sex === 1) {
    gender.value = "男"
  } else if (user.sex === 2) {
    gender.value = "女"
  } else {
    gender.value = "未知"
  }
  vipExpireTime.value = formatTimestamp(user.vipExpireTime)
  registerTime.value = formatTimestamp(user.createAt)
  userData.value = user
  openDetail.value = true
}

//查询用户
async function queryUserList() {
  try {
    loading.value = true;
    const result = await getRequest("/userList",)
    if (localMode) {
      await Promise.all(result.data.list.map(async user => {
        user.avatar = await localAvatar(user.avatar);
        if (user.vipExpireTime <= Date.now()/1000) user.vip=0;
      }));
    }
    userList.value = result.data.list
  } catch (err) {
    smartSentry.captureError(err);
  } finally {
    loading.value = false;
  }
}


</script>

<style scoped lang="less">
:deep(.ant-table-thead > tr > th) {
  background: #f7f5fb !important;
  color: #5d596b;
  font-weight: 600;
}
:deep(.ant-btn-primary) {
  background: linear-gradient(135deg, #ff8ea3, #f26f8d);
  border: none;
}
:deep(.ant-tag) {
  border-radius: 999px;
}

.soul-user-drawer :deep(.ant-drawer-body) { background: #faf9fc; }

.soul-user-card {
  background: #fff;
  border: 1px solid #f0eef4;
  border-radius: 16px;
  padding: 8px 8px 4px;
  margin-top: 12px;
}
.soul-user-card-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 12px 16px 4px;
}
.soul-user-card-title { font-size: 18px; font-weight: 700; }
.soul-user-card-count { color: #8a8699; }
.soul-vip-tag {
  margin-left: 6px;
  color: #b8860b !important;
  background: #fff6d8 !important;
  border-color: #f0d48a !important;
}
:deep(.soul-user-avatar img), :deep(.soul-drawer-avatar img) { border-radius: 12px; object-fit: cover; }
.soul-drawer-card {
  background: #fff;
  border: 1px solid #f0eef4;
  border-radius: 16px;
  padding: 20px;
}
.soul-drawer-head { display: flex; align-items: center; gap: 16px; margin-bottom: 18px; }
.soul-drawer-avatar { width: 72px; height: 72px; border-radius: 18px; overflow: hidden; }
.soul-drawer-fallback { background: #f5f4f8; }
.soul-drawer-name { font-size: 20px; font-weight: 700; }
.soul-drawer-sub { color: #8a8699; margin-top: 4px; }
.soul-drawer-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px 18px;
}
.soul-drawer-grid span { color: #8a8699; margin-right: 8px; }
</style>

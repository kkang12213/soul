<template>
  <context-holder/>
  <div class="soul-banner-card">
  <div class="soul-banner-title">Banner 列表</div>
  <a-button type="primary" style="margin-bottom: 14px" @click="addBanner">添加</a-button>

  <a-table :columns="columns" :data-source="dataList">

    <template #bodyCell="{ column, record }">

      <template v-if="column.key === 'picture'">
        <a-image class="soul-banner-thumb" :src="record.picture" :width="200" :height="80"/>
      </template>

      <template v-if="column.key === 'url'">
        <a class="soul-banner-link">{{ record.url }}</a>
      </template>
      <template v-if="column.key === 'action'">
        <a-button type="primary" style="margin-left: 0px" @click="switchOpenDrawer(record)">编辑
        </a-button>
        <a-popconfirm title="确定删除？" @confirm="deleteBanner(record)">
          <template #icon>
            <question-circle-outlined style="color: red"/>
          </template>
          <a-button type="primary" danger style="margin-left: 10px" :loading="deleteLoading">删除</a-button>
        </a-popconfirm>
      </template>

    </template>

  </a-table>
  </div>
  <a-drawer
      width="500"
      v-model:open="openDrawer"
      class="custom-class"
      root-class-name="root-class-name"
      :title="drawerTitle"
      placement="right"
      @after-open-change="afterOpenChange"
  >

    <a-col>
      <a-row style="margin-bottom: 10px">
        <span>图片：</span>
      </a-row>
      <a-row style="margin-bottom: 10px">
        <a-upload
            v-model:file-list="fileList"
            name="file"
            :custom-request="uploadFile"
            :headers="headers"
            @change="uploadHandleChange"
        >
          <a-button>
            <upload-outlined/>
            上传图片
          </a-button>
        </a-upload>
      </a-row>
      <a-row style="margin-bottom: 0px">
        <a-image :src="currentData.picture" :width="250"/>
      </a-row>
      <a-divider/>

    </a-col>

    <a-row style="margin-bottom: 10px">
      <span>跳转链接：</span>
    </a-row>
    <a-input :placeholder="currentData.url" v-model:value="currentData.url" style="margin-bottom: 30px"/>
    <a-popconfirm title="确定提交？" @confirm="submit">
      <a-button type="primary" :loading="loading">提交</a-button>
    </a-popconfirm>


  </a-drawer>

</template>

<script setup>
import {onMounted, ref} from "vue";
import {getRequest, postRequest} from "/@/lib/axios.js";
import {smartSentry} from "/@/lib/smart-sentry.js";
import OSS from "ali-oss";
import {message} from "ant-design-vue";

const [messageApi, contextHolder] = message.useMessage();
const dataList = ref([])
const openDrawer = ref(false)
const currentData = ref({picture: "", url: ""})
const loading = ref(false)
const deleteLoading = ref(false)
const drawerTitle = ref("")

function addBanner() {
  currentData.value = {picture: "", url: "", id: -1}
  drawerTitle.value = "添加 Banner"
  openDrawer.value = true
}

function switchOpenDrawer(data) {
  drawerTitle.value = "编辑 Banner"
  openDrawer.value = !openDrawer.value
  currentData.value = { ...data }
}

let listVersion = 0
async function getList() {
  const version = ++listVersion
  try {
    var response = await getRequest("/getBanners")
    if (version === listVersion) dataList.value = response.data
  } catch (e) {
    smartSentry.captureError(e)
  }
}

async function uploadFile(event) {
  try {
    if (!oss) await initOSS()
    // object表示上传到OSS的文件名称。
    // file表示浏览器中需要上传的文件，支持HTML5 file和Blob类型。
    const result = await oss.put("admin/banner/" + event.file.name, event.file)
    fileList.value = []
    currentData.value.picture = result.url
  } catch (e) {
    fileList.value = []
    messageApi.error('图片上传失败，请重试')
    smartSentry.captureError(e)
  }
}

function uploadHandleChange(value) {
  console.log(value)
}

async function submit() {
  try {
    loading.value = true
    let response = await postRequest("/setBanner", {
      picture: currentData.value.picture,
      url: currentData.value.url,
      id: currentData.value.id
    })
    messageApi.info('提交成功')
    openDrawer.value = false
    await getList()
  } catch (e) {
    smartSentry.captureError(e)
  } finally {
    loading.value = false
  }
}

async function deleteBanner(data) {
  try {
    deleteLoading.value = true
    let response = await postRequest("/deleteBanner", {id: data.id})
    messageApi.info("已删除")
    ++listVersion
    dataList.value = dataList.value.filter(item => item.id !== data.id)
  } catch (e) {
    smartSentry.captureError(e)
  } finally {
    deleteLoading.value = false
  }
}

let oss;

async function initOSS() {
  const info = await getRequest('/aliSts/signature');
  oss = new OSS({
    // yourRegion填写Bucket所在地域。以华东1（杭州）为例，Region填写为oss-cn-hangzhou。
    region: 'oss-cn-guangzhou',
    // 从STS服务获取的临时访问密钥（AccessKey ID和AccessKey Secret）。
    accessKeyId: info.AccessKeyId,
    accessKeySecret: info.AccessKeySecret,
    // 从STS服务获取的安全令牌（SecurityToken）。
    stsToken: info.SecurityToken,
    refreshSTSToken: async () => {
      // 向您搭建的STS服务获取临时访问凭证。
      const info = await getRequest('/aliSts/signature');
      return {
        accessKeyId: info.AccessKeyId,
        accessKeySecret: info.AccessKeySecret,
        stsToken: info.SecurityToken
      }
    },
    // 刷新临时访问凭证的时间间隔，单位为毫秒。
    refreshSTSTokenInterval: 300000,
    // 填写Bucket名称。
    bucket: 'matchmagic',
    secure: true,
  });
}

onMounted(() => {
  getList()
})
const columns = [
  {
    title: '图片',
    dataIndex: 'picture',
    key: 'picture',
  },
  {
    title: '跳转链接',
    dataIndex: 'url',
    key: 'url',
  }, {
    title: '操作',
    dataIndex: 'action',
    key: 'action',
  },
];

const fileList = ref([]);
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
.soul-banner-card {
  background: #fff;
  border: 1px solid #f0eef4;
  border-radius: 16px;
  padding: 18px 20px 8px;
}
.soul-banner-title { font-size: 18px; font-weight: 700; margin-bottom: 12px; }
:deep(.soul-banner-thumb), :deep(.ant-image-img) { border-radius: 12px; object-fit: cover; }
.soul-banner-link { color: #e0414f; }
</style>

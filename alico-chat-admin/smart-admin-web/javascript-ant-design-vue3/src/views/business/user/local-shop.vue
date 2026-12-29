<template>
  <a-space wrap>
    <a-button type="primary" @click="show('gifts')">礼物商城</a-button>
    <a-button @click="show('members')">会员权益</a-button>
    <a-button @click="show('media')">图片审核</a-button>
    <a-button @click="show('orders')">赠送记录</a-button>
    <a-button @click="show('calls')">通话记录</a-button>
    <a-button @click="show('deliveries')">离线推送</a-button>
    <a-button @click="show('recharges')">模拟充值</a-button>
    <a-button @click="show('profiles')">资料查询</a-button>
    <a-button @click="show('cases')">运营中心</a-button>
    <a-button @click="show('rules')">金币配置</a-button>
    <a-button @click="show('ads')">广告管理</a-button>
    <a-button @click="show('features')">功能配置</a-button>
  </a-space>
  <a-drawer v-model:open="open" title="本地社交管理" width="75%">
    <template #extra><a-button @click="load">刷新</a-button></template>
    <a-alert v-if="error" type="error" :message="error" />
    <a-spin :spinning="loading">
      <a-tabs v-model:activeKey="tab">
        <a-tab-pane key="gifts" tab="礼物商城">
          <a-table row-key="slot" :data-source="data.catalog" :pagination="false">
            <a-table-column title="礼物" data-index="name" />
            <a-table-column title="金币单价"><template #default="{record}">
              <a-input-number v-model:value="record.price" :precision="0" :min="1" :max="100000" />
            </template></a-table-column>
            <a-table-column title="会员专属"><template #default="{record}">
              <a-switch v-model:checked="record.premium" :checked-value="1" :un-checked-value="0" />
            </template></a-table-column>
            <a-table-column title="上架"><template #default="{record}">
              <a-switch v-model:checked="record.enabled" :checked-value="1" :un-checked-value="0" />
            </template></a-table-column>
            <a-table-column title="背包持有量" data-index="stock" />
            <a-table-column title="操作"><template #default="{record}">
              <a-button @click="save(record)">保存</a-button>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="members" tab="会员权益">
          <a-alert message="有效会员享受徽章、签到双倍和专属礼物购买权。时间按本机时区显示。" />
          <a-list :data-source="data.members">
            <template #renderItem="{item}">
              <a-list-item>
                <a-list-item-meta :title="item.nickname + ' · ID ' + item.uid" :description="item.active ? '有效会员' : '未开通或已过期'" />
                <a-space>
                  <a-date-picker v-model:value="item.date" show-time value-format="X" />
                  <a-button :disabled="!item.date" @click="save({uid:item.uid,expiry:Number(item.date)})">保存有效期</a-button>
                  <a-popconfirm title="确认取消该用户会员？" @confirm="save({uid:item.uid,expiry:0})">
                    <a-button danger :disabled="!item.active">取消会员</a-button>
                  </a-popconfirm>
                </a-space>
              </a-list-item>
            </template>
          </a-list>
        </a-tab-pane>
        <a-tab-pane key="media" tab="图片审核">
          <a-list :data-source="data.media">
            <template #renderItem="{item}">
              <a-list-item>
                <a-space>
                  <a-image v-if="photos[item.media]" :width="96" :src="photos[item.media]" />
                  <a-button v-else @click="preview(item.media)">查看图片</a-button>
                  ID {{ item.uid }} · {{ item.target==='post'?'动态':'头像' }} · {{ item.posted }}
                </a-space>
                <a-popconfirm title="移除后不可恢复，确认移除？" @confirm="save({media:item.media})">
                  <a-button danger>移除</a-button>
                </a-popconfirm>
              </a-list-item>
            </template>
          </a-list>
        </a-tab-pane>
        <a-tab-pane key="orders" tab="赠送记录">
          <a-table :data-source="data.orders">
            <a-table-column title="赠送时间" data-index="sent" />
            <a-table-column title="赠送人 ID" data-index="sender" />
            <a-table-column title="收礼人 ID" data-index="recipient" />
            <a-table-column title="礼物" data-index="body" />
            <a-table-column title="金币价值" data-index="price" />
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="calls" tab="通话记录">
          <a-table :data-source="data.calls">
            <a-table-column title="发起时间" data-index="started" />
            <a-table-column title="主叫 ID" data-index="caller" />
            <a-table-column title="被叫 ID" data-index="callee" />
            <a-table-column title="类型"><template #default="{record}">{{ types[record.mode] }}</template></a-table-column>
            <a-table-column title="状态"><template #default="{record}">{{ states[record.state] }}</template></a-table-column>
            <a-table-column title="接通时长（秒）" data-index="seconds" />
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="deliveries" tab="离线推送">
          <a-alert message="已发布表示通知服务已接收。在线客户端已经确认的事件不会重复推送。" />
          <a-table :data-source="data.deliveries">
            <a-table-column title="时间" data-index="created" />
            <a-table-column title="接收 ID" data-index="recipient" />
            <a-table-column title="类型"><template #default="{record}">{{ types[record.kind] }}</template></a-table-column>
            <a-table-column title="投递结果"><template #default="{record}">{{ states[record.state] }}</template></a-table-column>
            <a-table-column title="发布次数" data-index="attempts" />
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="recharges" tab="模拟充值">
          <a-alert message="仅展示本地模拟订单，未发生实际支付。" />
          <a-table row-key="id" :data-source="data.recharges">
            <a-table-column title="流水号" data-index="id" />
            <a-table-column title="时间" data-index="stamp" />
            <a-table-column title="用户 ID" data-index="uid" />
            <a-table-column title="模拟方式"><template #default="{record}">{{ channels[record.channel] }}</template></a-table-column>
            <a-table-column title="模拟金额（元）" data-index="yuan" />
            <a-table-column title="到账金币" data-index="amount" />
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="profiles" tab="资料查询">
          <a-table row-key="uid" :data-source="data.profiles">
            <a-table-column title="用户 ID" data-index="uid" />
            <a-table-column title="昵称" data-index="nickname" />
            <a-table-column title="城市" data-index="city" />
            <a-table-column title="年龄" data-index="age" />
            <a-table-column title="身高（厘米）" data-index="height" />
            <a-table-column title="职业" data-index="profession" />
            <a-table-column title="体重（公斤）" data-index="weight" />
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="cases" tab="运营中心">
          <a-space v-if="data.overview" wrap>
            <a-tag>用户 {{ data.overview.users }}</a-tag><a-tag color="orange">待办 {{ data.overview.pending }}</a-tag>
            <a-tag>邀请绑定 {{ data.overview.invited }}</a-tag><a-tag>通话中 {{ data.overview.calls }}</a-tag>
          </a-space>
          <a-alert message="本地模拟审核，不代表核验真实身份、发放奖励或完成资金结算。举报和注销申请通过仅表示受理，不会删除账号。" />
          <a-checkbox v-model:checked="signoffOnly">只看注销申请</a-checkbox>
          <a-table :key="String(signoffOnly)" row-key="id" :data-source="signoffOnly ? data.cases?.filter(row=>row.kind==='注销申请') : data.cases">
            <a-table-column title="申请人" data-index="owner"/>
            <a-table-column title="类型" data-index="kind"/>
            <a-table-column title="对象 ID" data-index="peer"/>
            <a-table-column title="说明" data-index="note"/>
            <a-table-column title="处理结果"><template #default="{record}">
              <template v-if="record.state==='pending'">
                <a-input v-model:value="record.reply" placeholder="填写回复" :maxlength="200"/>
                <a-button type="link" :disabled="!record.reply.trim()" @click="save({caseId:record.id,decision:'approved',reply:record.reply})">{{ record.kind==='注销申请'?'受理':'通过' }}</a-button>
                <a-button type="link" danger :disabled="!record.reply.trim()" @click="save({caseId:record.id,decision:'rejected',reply:record.reply})">拒绝</a-button>
              </template>
              <span v-else>{{ record.state==='approved'?(record.kind==='注销申请'?'已受理':'已通过'):'已拒绝' }} · {{ record.reply }}</span>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="invites" tab="邀请关系">
          <a-table row-key="uid" :data-source="data.invites">
            <a-table-column title="用户 ID" data-index="uid"/>
            <a-table-column title="邀请人 ID" data-index="inviter"/>
            <a-table-column title="绑定时间" data-index="bound"/>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="notices" tab="系统公告">
          <a-space><a-input v-model:value="notice" :maxlength="300" placeholder="填写本地公告"/>
            <a-button :disabled="!notice.trim()" @click="publishNotice">发布公告</a-button></a-space>
          <a-table row-key="id" :data-source="data.notices">
            <a-table-column title="内容" data-index="body"/>
            <a-table-column title="操作"><template #default="{record}">
              <a-button v-if="record.active" @click="save({noticeId:record.id})">撤下</a-button><span v-else>已撤下</span>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="rules" tab="金币配置">
          <a-alert message="仅本地模拟。初始金币仅限新钱包，签到至少 1 金币。模拟元价填 0 下架，最高 100000。渠道在功能配置中管理。"/>
          <a-table row-key="rule" :data-source="data.rules" :pagination="false">
            <a-table-column title="项目" data-index="title"/>
            <a-table-column title="数值"><template #default="{record}">
              <a-input-number v-model:value="record.draft" :precision="0" :min="['local.daily','local.member'].includes(record.rule)?1:0" :max="100000"/>
            </template></a-table-column>
            <a-table-column title="操作"><template #default="{record}">
              <a-button :disabled="record.draft==null || record.draft===Number(record.amount)" @click="saveRule(record)">保存</a-button>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="ads" tab="广告管理">
          <a-alert message="各计划独立保存，广告位开关即时生效。时间按浏览器本地时区选择，日限按北京时间每天每账号每计划计算，0 不限。权重越大越容易被选中。"/>
          <a-space wrap>
            <a-button v-for="(name,slot) in placements" :key="slot" @click="addPlan(slot)">新增{{name}}</a-button>
            <a-button @click="refreshReport">刷新统计</a-button>
          </a-space>
          <a-card v-for="ad in data.ads" :key="ad.slot+ad.pos" :title="ad.label+' · 计划 '+ad.pos">
            <template #extra>
              <a-space>
                <a-tag>{{ad.phase}}</a-tag>
                <a-switch v-if="ad.pos===1" :checked="ad.enabled===1" :disabled="ad.saving" checked-children="广告位开" un-checked-children="广告位关" @change="v=>toggleAd(ad,v)"/>
              </a-space>
            </template>
            <a-space direction="vertical">
            <a-space wrap>
              <a-upload accept="image/jpeg,image/png" :show-upload-list="false" :before-upload="file=>chooseAd(ad,file)">
                <a-button>{{ad.file?.name || '选择图片'}}</a-button>
              </a-upload>
              <a-button v-if="ad.media" @click="preview(ad.media)">预览已保存图片</a-button>
              <a-input v-model:value="ad.caption" :maxlength="40" placeholder="广告标题（选填）"/>
              <a-select v-model:value="ad.destination" :options="destinations"/>
            </a-space>
            <a-space wrap>
              <span>上线 <a-date-picker v-model:value="ad.startDate" show-time value-format="X" placeholder="立即"/></span>
              <span>下线 <a-date-picker v-model:value="ad.endDate" show-time value-format="X" placeholder="不限"/></span>
            </a-space>
            <a-space wrap>
              <span>{{placements[ad.slot]}}{{timed(ad.slot)?'秒数':'轮播秒数'}} <a-input-number v-model:value="ad.seconds" :min="1" :max="timed(ad.slot)?10:120" :precision="0"/></span>
              <span>权重 <a-input-number v-model:value="ad.weight" :min="1" :max="10000" :precision="0"/></span>
              <span>每日上限 <a-input-number v-model:value="ad.dailyCap" :min="0" :max="10000" :precision="0"/></span>
            </a-space>
            <a-space wrap>
              <span>计划启用 <a-switch :checked="ad.active===1" @change="v=>ad.active=v?1:0"/></span>
              <span>VIP 免广告 <a-switch :checked="ad.vipFree===1" @change="v=>ad.vipFree=v?1:0"/></span>
              <span>曝光点击统计 <a-switch :checked="ad.tracking===1" @change="v=>ad.tracking=v?1:0"/></span>
              <a-button type="primary" :loading="ad.saving" @click="saveAd(ad)">保存广告</a-button>
            </a-space>
            <a-typography-text>今日曝光 {{ad.todayViews}} · 今日点击 {{ad.todayClicks}} · 累计曝光 {{ad.impressions}} · 累计点击 {{ad.clicks}} · 点击率 {{ad.impressions ? (100*ad.clicks/ad.impressions).toFixed(2)+'%' : '—'}}</a-typography-text>
            </a-space>
            <div v-if="photos[ad.media]"><a-image :src="photos[ad.media]" :width="180"/></div>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="features" tab="功能配置">
          <a-alert message="刷新客户端后更新入口。动态广场关闭时同步暂停发布和互动。搜索、匹配、筛选、转发、复制和表情仅控制客户端入口。关闭套餐不影响已开通的有效期，关闭通话不打断已接通的线路。关闭新增置顶或免打扰不影响已有设置，用户仍可取消。"/>
          <a-input-search v-model:value="featureQuery" allow-clear placeholder="搜索功能名称或配置键"/>
          <a-table row-key="feature" :data-source="data.features?.filter(f=>(f.title+f.feature).toLowerCase().includes(featureQuery.trim().toLowerCase()))" :pagination="false">
            <a-table-column title="功能" data-index="title"/>
            <a-table-column title="配置键" data-index="feature"/>
            <a-table-column title="允许新操作"><template #default="{record}">
              <a-switch :checked="record.enabled===1" @change="v=>save({feature:record.feature,enabled:v?1:0})"/>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="posts" tab="动态管理">
          <a-table row-key="id" :data-source="data.posts">
            <a-table-column title="动态 ID" data-index="id"/>
            <a-table-column title="发布者" data-index="uid"/>
            <a-table-column title="正文" data-index="content"/>
            <a-table-column title="可见性"><template #default="{record}">
              <a-button @click="save({postId:record.id,enabled:record.hidden?1:0})">{{ record.hidden?'恢复展示':'下架动态' }}</a-button>
            </template></a-table-column>
          </a-table>
        </a-tab-pane>
        <a-tab-pane key="sms" tab="短信记录">
          <a-alert message="最近 100 次发送请求。已受理仅表示平台接单，不代表手机已收到。"/>
          <a-table row-key="id" :data-source="data.sms">
            <a-table-column title="时间" data-index="created"/>
            <a-table-column title="手机号" data-index="masked"/>
            <a-table-column title="阿里云状态"><template #default="{record}">{{ record.state==='accepted'?'已受理':'未确认' }}</template></a-table-column>
          </a-table>
        </a-tab-pane>
      </a-tabs>
    </a-spin>
  </a-drawer>
</template>
<script setup>
import {ref} from 'vue';
import {message} from 'ant-design-vue';
import {getRequest,postRequest} from '/@/lib/axios.js';
const destinations=['不跳转','动态广场','消息列表','我的页面'].map((label,i)=>({label,value:['none','feed','inbox','mine'][i]}));
function chooseAd(ad,file) {
  if(file.size>5242880 || !['image/png','image/jpeg'].includes(file.type)) {
    message.error('请选择 5 MB 内的 JPEG 或 PNG');
  } else ad.file=file;
  return false;
}
const placements={splash:'开屏',banner:'横幅',stream:'信息流',popup:'弹窗',floating:'悬浮'};
const timed=slot=>slot==='splash' || slot==='popup';
function addPlan(slot) {
  const plans=data.value.ads.filter(a=>a.slot===slot);
  data.value.ads.push({slot,pos:Math.max(...plans.map(a=>a.pos))+1,revision:-1,label:plans[0].label,phase:'未保存',
    caption:'',destination:'none',seconds:plans[0].seconds,weight:1,dailyCap:0,active:0,vipFree:0,tracking:1,
    impressions:0,clicks:0,todayViews:0,todayClicks:0});
}
async function refreshReport() {
  const {data:summary}=await getRequest('/localShop/summary');
  for(const ad of data.value.ads) {
    const current=summary.ads.find(a=>a.slot===ad.slot && a.pos===ad.pos);
    if(current && ad.revision>=0) {
      for(const key of ['phase','enabled','todayViews','todayClicks','impressions','clicks']) ad[key]=current[key];
    }
  }
}
async function saveAd(ad) {
  if(!ad.media && !ad.file) return message.error('请先选择图片');
  if(!ad.seconds || !ad.weight || ad.dailyCap==null) return message.error('请填写时长、权重和每日上限');
  if(ad.endDate && Number(ad.endDate)<=Number(ad.startDate||0)) return message.error('下线时间必须晚于上线时间');
  const form=new FormData();
  form.append('starts',ad.startDate||0);
  form.append('ends',ad.endDate||0);
  for(const key of ['slot','pos','revision','caption','destination','seconds','active','weight','dailyCap','vipFree','tracking']) form.append(key,ad[key]);
  if(ad.file) form.append('file',ad.file);
  ad.saving=true;
  try {
    const res=await postRequest('/localShop/ad',form);
    if(ad.file) ad.media=res.data;
    ad.file=null;
    ad.revision++;
    message.success('广告已保存');
    await refreshReport();
  } finally {ad.saving=false;}
}
async function toggleAd(ad,on) {
  ad.saving=true;
  try {
    await postRequest('/localShop/change',{feature:ad.slot,enabled:on?1:0});
    ad.enabled=on?1:0;
    data.value.features.find(f=>f.feature===ad.slot).enabled=ad.enabled;
    await refreshReport();
  } finally {ad.saving=false;}
}
const featureQuery=ref('');
const signoffOnly=ref(false);
const notice=ref('');
async function publishNotice() {
  await save({notice:notice.value});
  notice.value='';
}
const channels={wechat:'微信支付',alipay:'支付宝',legacy:'未指定'};
const types={message:'新消息',voice:'语音',video:'视频'};
const states={ringing:'响铃中',connecting:'接通中',connected:'通话中',ended:'已结束',interrupted:'已中断',failed:'失败',declined:'已拒绝',cancelled:'已取消',missed:'未接听',seen:'在线确认',pending:'待投递',published:'已发布',unbound:'未绑定',skipped:'已跳过'};
const open=ref(false), tab=ref('gifts'), data=ref({}), photos=ref({}), loading=ref(false), error=ref('');
function show(key) {
  featureQuery.value='';
  tab.value=key;
  open.value=true;
  load();
}
async function load() {
  loading.value=true;
  error.value='';
  try {
    const res=await getRequest('/localShop/summary');
    data.value=res.data;
    data.value.ads.forEach(ad=>{
      ad.startDate=ad.starts?String(ad.starts):undefined;
      ad.endDate=ad.ends?String(ad.ends):undefined;
    });
    data.value.rules.forEach(r=>r.draft=Number(r.amount));
    photos.value={};
    data.value.members.forEach(m=>m.date=m.expiry?String(m.expiry):undefined);
  } catch(e) {
    error.value=e.msg || '加载失败，请刷新重试';
  } finally {loading.value=false;}
}
async function preview(key) {
  const res=await getRequest('/localShop/photo/'+key);
  photos.value[key]=res.data;
}
async function saveRule(record) {
  const amount=String(record.draft);
  await postRequest('/localShop/change',{rule:record.rule,amount,previous:record.amount});
  record.amount=amount;
  message.success('已保存');
}
async function save(change) {
  await postRequest('/localShop/change',change);
  message.success('已保存');
  await load();
}
</script>

<template>
  <div class="soul-admin soul-ops">
    <a-space wrap>
      <a-button type="primary" @click="goOps('/ops/gifts')">礼物商城</a-button>
      <a-button @click="goOps('/ops/members')">会员权益</a-button>
      <a-button @click="goOps('/ops/media')">图片审核</a-button>
      <a-button @click="goOps('/ops/posts')">动态管理</a-button>
      <a-button @click="goOps('/ops/orders')">赠送记录</a-button>
      <a-button @click="goOps('/ops/calls')">通话记录</a-button>
      <a-button @click="goOps('/ops/deliveries')">离线推送</a-button>
      <a-button @click="goOps('/ops/sms')">短信记录</a-button>
      <a-button @click="goOps('/ops/recharges')">模拟充值</a-button>
      <a-button @click="goOps('/ops/profiles')">资料查询</a-button>
      <a-button @click="goOps('/ops/cases')">运营中心</a-button>
      <a-button @click="goOps('/ops/notices')">系统公告</a-button>
      <a-button @click="goOps('/ops/invites')">邀请关系</a-button>
      <a-button @click="goOps('/ops/rules')">金币配置</a-button>
      <a-button @click="goOps('/ops/ads')">广告管理</a-button>
      <a-button @click="goOps('/ops/ad-report')">广告报表</a-button>
      <a-button @click="goOps('/ops/features')">功能配置</a-button>
    </a-space>
  </div>
  <a-drawer v-model:open="open" title="本地社交管理" width="75%">
    <template #extra><a-button @click="load">刷新</a-button></template>
    <a-alert v-if="error" type="error" :message="error" />
    <a-spin :spinning="loading">
      <a-tabs v-model:activeKey="tab">
        <a-tab-pane key="gifts" tab="礼物商城">
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="slot" :data-source="data.catalog" :pagination="false">
              <a-table-column title="礼物"><template #default="{record}">
                <span class="gift-cell">
                  <span class="gift-thumb"><i class="gift-sprite" :style="giftSprite(record.slot)"></i></span>
                  <span class="gift-name">{{ record.name }}</span>
                </span>
                <a-tag v-if="record.premium===1" color="purple">VIP</a-tag>
              </template></a-table-column>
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
                <a-button type="primary" @click="save(record)">保存</a-button>
              </template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="members" tab="会员权益">
          <a-alert message="有效会员享受徽章、签到双倍和专属礼物购买权。时间按本机时区显示。" />
          <div class="soul-member-list">
            <div v-for="item in data.members" :key="item.uid" class="soul-member-row">
              <img v-if="item.avatarUrl" class="soul-member-avatar" :src="item.avatarUrl" alt="" />
              <div v-else class="soul-member-avatar soul-member-fallback"></div>
              <div class="soul-member-info">
                <div class="nm">{{ item.nickname }} · ID {{ item.uid }}</div>
                <a-tag :color="item.active ? 'gold' : 'default'">{{ item.active ? '有效会员' : '未开通或已过期' }}</a-tag>
              </div>
              <a-space wrap class="soul-member-actions">
                <a-date-picker v-model:value="item.date" show-time value-format="X" />
                <a-button :disabled="!item.date" @click="save({uid:item.uid,expiry:Number(item.date)})">保存有效期</a-button>
                <a-popconfirm title="确认取消该用户会员？" @confirm="save({uid:item.uid,expiry:0})">
                  <a-button danger :disabled="!item.active">取消会员</a-button>
                </a-popconfirm>
              </a-space>
            </div>
          </div>
        </a-tab-pane>
        <a-tab-pane key="media" tab="图片审核">
          <div class="soul-media-list">
            <div v-for="item in data.media" :key="item.media" class="soul-media-row">
              <a-image v-if="photos[item.media]" :width="72" :height="72" :src="photos[item.media]" class="soul-media-thumb" />
              <a-button v-else class="soul-media-thumb" @click="preview(item.media)">查看图片</a-button>
              <div class="soul-media-meta">
                <span>ID {{ item.uid }}</span>
                <a-tag :color="item.target==='post' ? 'purple' : 'magenta'">{{ item.target==='post'?'动态':'头像' }}</a-tag>
                <span class="muted">{{ item.posted }}</span>
              </div>
              <a-popconfirm title="移除后不可恢复，确认移除？" @confirm="save({media:item.media})">
                <a-button danger ghost>移除</a-button>
              </a-popconfirm>
            </div>
          </div>
        </a-tab-pane>
        <a-tab-pane key="orders" tab="赠送记录">
          <a-card class="soul-table-card" :bordered="false">
            <a-table :data-source="data.orders">
              <a-table-column title="赠送时间" data-index="sent" />
              <a-table-column title="赠送人 ID" data-index="sender" />
              <a-table-column title="收礼人 ID" data-index="recipient" />
              <a-table-column title="礼物" data-index="body" />
              <a-table-column title="金币价值" data-index="price" />
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="calls" tab="通话记录">
          <a-card class="soul-table-card" :bordered="false">
            <a-table :data-source="data.calls">
              <a-table-column title="发起时间" data-index="started" />
              <a-table-column title="主叫 ID" data-index="caller" />
              <a-table-column title="被叫 ID" data-index="callee" />
              <a-table-column title="类型"><template #default="{record}">{{ types[record.mode] }}</template></a-table-column>
              <a-table-column title="状态"><template #default="{record}">{{ states[record.state] }}</template></a-table-column>
              <a-table-column title="接通时长（秒）" data-index="seconds" />
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="deliveries" tab="离线推送">
          <a-alert message="已发布表示通知服务已接收。在线客户端已经确认的事件不会重复推送。" />
          <a-card class="soul-table-card" :bordered="false">
            <a-table :data-source="data.deliveries">
              <a-table-column title="时间" data-index="created" />
              <a-table-column title="接收 ID" data-index="recipient" />
              <a-table-column title="类型"><template #default="{record}">{{ types[record.kind] }}</template></a-table-column>
              <a-table-column title="投递结果"><template #default="{record}">{{ states[record.state] }}</template></a-table-column>
              <a-table-column title="发布次数" data-index="attempts" />
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="recharges" tab="模拟充值">
          <a-alert message="仅展示本地模拟订单，未发生实际支付。" />
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="id" :data-source="data.recharges">
              <a-table-column title="流水号" data-index="id" />
              <a-table-column title="时间" data-index="stamp" />
              <a-table-column title="用户 ID" data-index="uid" />
              <a-table-column title="模拟方式"><template #default="{record}">{{ channels[record.channel] }}</template></a-table-column>
              <a-table-column title="模拟金额（元）" data-index="yuan" />
              <a-table-column title="到账金币" data-index="amount" />
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="profiles" tab="资料查询">
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="uid" :data-source="data.profiles">
              <a-table-column title="用户 ID" data-index="uid" />
              <a-table-column title="昵称" data-index="nickname" />
              <a-table-column title="城市" data-index="city" />
              <a-table-column title="年龄" data-index="age" />
              <a-table-column title="身高（厘米）" data-index="height" />
              <a-table-column title="职业" data-index="profession" />
              <a-table-column title="体重（公斤）" data-index="weight" />
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="cases" tab="运营中心">
          <div v-if="data.overview" class="soul-metrics">
            <div class="soul-metric"><div class="lbl">用户</div><div class="num">{{ data.overview.users }}</div></div>
            <div class="soul-metric warn"><div class="lbl">待办</div><div class="num">{{ data.overview.pending }}</div></div>
            <div class="soul-metric"><div class="lbl">邀请绑定</div><div class="num">{{ data.overview.invited }}</div></div>
            <div class="soul-metric ok"><div class="lbl">通话中</div><div class="num">{{ data.overview.calls }}</div></div>
          </div>
          <a-alert message="本地模拟审核，不代表核验真实身份、发放奖励或完成资金结算。举报和注销申请通过仅表示受理，不会删除账号。" />
          <a-checkbox v-model:checked="signoffOnly">只看注销申请</a-checkbox>
          <a-card class="soul-table-card" :bordered="false">
            <a-table :key="String(signoffOnly)" row-key="id" :data-source="signoffOnly ? data.cases?.filter(row=>row.kind==='注销申请') : data.cases">
              <a-table-column title="申请人" data-index="owner"/>
              <a-table-column title="类型"><template #default="{record}">
                <a-tag :color="record.kind==='注销申请'?'magenta':(record.kind==='举报'?'purple':'blue')">{{ record.kind }}</a-tag>
              </template></a-table-column>
              <a-table-column title="对象 ID" data-index="peer"/>
              <a-table-column title="说明" data-index="note"/>
              <a-table-column title="处理结果"><template #default="{record}">
                <template v-if="record.state==='pending'">
                  <a-input v-model:value="record.reply" placeholder="填写回复" :maxlength="200"/>
                  <a-popconfirm
                    :title="record.kind==='注销申请' ? '确认受理注销？受理不等于删除账号。' : (record.kind==='举报' ? '确认受理举报？受理不会自动封号。' : '确认通过？')"
                    @confirm="save({caseId:record.id,decision:'approved',reply:record.reply})"
                  >
                    <a-button type="link" :disabled="!record.reply.trim()">{{ record.kind==='注销申请'||record.kind==='举报'?'受理':'通过' }}</a-button>
                  </a-popconfirm>
                  <a-popconfirm title="确认拒绝该工单？" @confirm="save({caseId:record.id,decision:'rejected',reply:record.reply})">
                    <a-button type="link" danger :disabled="!record.reply.trim()">拒绝</a-button>
                  </a-popconfirm>
                </template>
                <span v-else>{{ record.state==='approved'?(record.kind==='注销申请'?'已受理':'已通过'):'已拒绝' }} · {{ record.reply }}</span>
              </template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="invites" tab="邀请关系">
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="uid" :data-source="data.invites">
              <a-table-column title="用户 ID" data-index="uid"/>
              <a-table-column title="邀请人 ID" data-index="inviter"/>
              <a-table-column title="绑定时间" data-index="bound"/>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="notices" tab="系统公告">
          <a-space><a-input v-model:value="notice" :maxlength="300" placeholder="填写本地公告"/>
            <a-button :disabled="!notice.trim()" @click="publishNotice">发布公告</a-button></a-space>
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="id" :data-source="data.notices">
              <a-table-column title="内容" data-index="body"/>
              <a-table-column title="操作"><template #default="{record}">
                <a-button v-if="record.active" @click="save({noticeId:record.id})">撤下</a-button><span v-else>已撤下</span>
              </template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="rules" tab="金币配置">
          <a-alert message="仅本地模拟。初始金币仅限新钱包，签到至少 1 金币。模拟元价填 0 下架，最高 100000。渠道在功能配置中管理。"/>
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="rule" :data-source="data.rules" :pagination="false">
              <a-table-column title="项目" data-index="title"/>
              <a-table-column title="数值"><template #default="{record}">
                <a-input-number v-model:value="record.draft" :precision="0" :min="['local.daily','local.member'].includes(record.rule)?1:0" :max="100000"/>
              </template></a-table-column>
              <a-table-column title="操作"><template #default="{record}">
                <a-button :disabled="record.draft==null || record.draft===Number(record.amount)" @click="saveRule(record)">保存</a-button>
              </template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="ads" tab="广告管理">
          <a-alert message="各计划独立保存，广告位开关即时生效。时间按浏览器本地时区选择，日限按北京时间每天每账号每计划计算，0 不限。权重越大越容易被选中。"/>
          <a-space wrap>
            <a-button v-for="(name,slot) in placements" :key="slot" @click="addPlan(slot)">新增{{name}}</a-button>
            <a-button @click="refreshReport">刷新统计</a-button>
            <a-button @click="tab='adReport'">查看广告报表</a-button>
          </a-space>
          <a-card v-for="ad in data.ads" :key="ad.slot+ad.pos" :title="ad.label+' · 计划 '+ad.pos">
            <template #extra>
              <a-space>
                <a-tag :color="ad.phase==='投放中'?'success':(ad.phase==='已暂停'?'default':'processing')">{{ad.phase}}</a-tag>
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
        <a-tab-pane key="adReport" tab="广告报表">
          <AdReport v-if="open && tab==='adReport' && !loading && !error" :placements="placements" :ads="data.ads"/>
        </a-tab-pane>
        <a-tab-pane key="features" tab="功能配置">
          <a-alert message="刷新客户端后更新入口。动态广场关闭时同步暂停发布和互动。搜索、匹配、筛选、转发、复制和表情仅控制客户端入口。关闭套餐不影响已开通的有效期，关闭通话不打断已接通的线路。关闭新增置顶或免打扰不影响已有设置，用户仍可取消。"/>
          <a-input-search v-model:value="featureQuery" allow-clear placeholder="搜索功能名称或配置键" style="max-width:360px;margin-bottom:12px"/>
          <a-card class="soul-table-card" :bordered="false">
          <a-table row-key="feature" :data-source="data.features?.filter(f=>(f.title+f.feature).toLowerCase().includes(featureQuery.trim().toLowerCase()))" :pagination="false">
            <a-table-column title="功能" data-index="title"/>
            <a-table-column title="配置键"><template #default="{record}">
              <a-tag color="blue">{{ record.feature }}</a-tag>
            </template></a-table-column>
            <a-table-column title="允许新操作"><template #default="{record}">
              <a-switch :checked="record.enabled===1" @change="v=>save({feature:record.feature,enabled:v?1:0})"/>
            </template></a-table-column>
          </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="posts" tab="动态管理">
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="id" :data-source="data.posts">
              <a-table-column title="动态 ID" data-index="id"/>
              <a-table-column title="发布者" data-index="uid"/>
              <a-table-column title="正文" data-index="content"/>
              <a-table-column title="可见性"><template #default="{record}">
                <a-space>
                  <a-tag :color="record.hidden ? 'default' : 'success'">{{ record.hidden ? '已下架' : '展示中' }}</a-tag>
                  <a-button @click="save({postId:record.id,enabled:record.hidden?1:0})">{{ record.hidden?'恢复展示':'下架动态' }}</a-button>
                </a-space>
              </template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
        <a-tab-pane key="sms" tab="短信记录">
          <a-alert message="最近 100 次发送请求。已受理仅表示平台接单，不代表手机已收到。"/>
          <a-card class="soul-table-card" :bordered="false">
            <a-table row-key="id" :data-source="data.sms">
              <a-table-column title="时间" data-index="created"/>
              <a-table-column title="手机号" data-index="masked"/>
              <a-table-column title="阿里云状态"><template #default="{record}">{{ record.state==='accepted'?'已受理':'未确认' }}</template></a-table-column>
            </a-table>
          </a-card>
        </a-tab-pane>
      </a-tabs>
    </a-spin>
  </a-drawer>
</template>
<script setup>
import {ref} from 'vue';
import {useRouter} from 'vue-router';
import AdReport from './ad-report.vue';
import giftsSprite from '/@/assets/images/gifts.webp';
import {message} from 'ant-design-vue';
import {getRequest,postRequest} from '/@/lib/axios.js';
import {localAvatar} from './local-avatar';
const router = useRouter();
function goOps(path){ router.push(path); }
const destinations=['不跳转','动态广场','消息列表','我的页面'].map((label,i)=>({label,value:['none','feed','inbox','mine'][i]}));
function chooseAd(ad,file) {
  if(file.size>5242880 || !['image/png','image/jpeg'].includes(file.type)) {
    message.error('请选择 5 MB 内的 JPEG 或 PNG');
  } else ad.file=file;
  return false;
}
function giftSprite(slot){
  const s=Number(slot)||0;
  return {backgroundImage:'url('+giftsSprite+')',backgroundPosition:((s%4)*100/3)+'% '+((Math.floor(s/4))*100/3)+'%'};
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
    await Promise.all((data.value.members||[]).map(async m=>{
      const raw=m.avatar||'';
      m.avatarUrl = raw.startsWith('http') || raw.startsWith('data:') ? raw : await localAvatar(raw);
    }));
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

<style scoped lang="less">
.soul-ops-group { margin-bottom: 12px; }
.soul-ops-label { color: #8a8699; font-size: 12px; font-weight: 600; margin-bottom: 6px; }
.soul-admin {
  gap: 10px !important;
  .soul-ops-label {
    display: block;
    width: 100%;
    margin: 8px 0 4px;
    color: #8a8699;
    font-size: 12px;
    font-weight: 600;
  }

  :deep(.ant-btn) {
    border-radius: 10px;
  }
  :deep(.ant-btn-primary) {
    background: linear-gradient(135deg, #ff8ea3, #f26f8d);
    border: none;
  }
  :deep(.ant-table) {
    border-radius: 12px;
    overflow: hidden;
  }
  :deep(.ant-table-thead > tr > th) {
    background: #f7f5fb !important;
    color: #5d596b;
    font-weight: 600;
  }
  :deep(.ant-card) {
    border-radius: 14px;
  }
  :deep(.ant-tag) {
    border-radius: 999px;
  }
  :deep(.ant-drawer-title) {
    font-weight: 700;
  }
}
.soul-metrics {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 12px;
  margin-bottom: 12px;
}
.soul-metric {
  background: #fff;
  border: 1px solid #eeeaf5;
  border-radius: 14px;
  padding: 14px 16px;
  box-shadow: 0 1px 2px rgba(20,19,26,.04);
}
.soul-metric .lbl { color: #8a8699; font-size: 12px; }
.soul-metric .num { font-size: 28px; font-weight: 700; color: #1f1b2d; line-height: 1.2; margin-top: 4px; }
.soul-metric.warn .num { color: #f5a524; }
.soul-metric.ok .num { color: #3bb273; }
.soul-member-grid, .soul-media-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
  gap: 12px;
}
.soul-member-card .soul-member-head { display:flex; justify-content:space-between; gap:8px; align-items:flex-start; }
.soul-member-card .nm { font-weight: 700; }
.soul-member-card .id, .soul-media-card .muted { color:#8a8699; font-size:12px; }
:deep(.ant-card) { border-radius: 14px; }
:deep(.ant-tabs-tab.ant-tabs-tab-active .ant-tabs-tab-btn) { color: #e4576d; }
:deep(.ant-tabs-ink-bar) { background: #e4576d; }
.soul-table-card { background:#fff; border-radius:14px; padding:4px 0; box-shadow:0 1px 2px rgba(20,19,26,.04); }
.gift-name { font-weight:600; margin-right:8px; }
.gift-cell { display:inline-flex; align-items:center; gap:10px; }
.gift-thumb { width:40px; height:40px; border-radius:10px; background:#23222c; display:inline-grid; place-items:center; overflow:hidden; }
.gift-sprite { width:34px; height:34px; display:block; background-size:400% 400%; background-repeat:no-repeat; }
.soul-member-list, .soul-media-list {
  background: #fff;
  border: 1px solid #f0eef4;
  border-radius: 16px;
  overflow: hidden;
}
.soul-member-row, .soul-media-row {
  display: flex;
  align-items: center;
  gap: 14px;
  padding: 14px 16px;
  border-bottom: 1px solid #f3f1f6;
}
.soul-member-row:last-child, .soul-media-row:last-child { border-bottom: none; }
.soul-member-avatar, .soul-media-thumb {
  width: 48px;
  height: 48px;
  border-radius: 12px;
  object-fit: cover;
  flex: none;
}
.soul-media-thumb { width: 72px; height: 72px; }
.soul-member-fallback { background: #f5f4f8; }
.soul-member-info { flex: 1; }
.soul-member-info .nm { font-weight: 700; margin-bottom: 4px; }
.soul-member-actions { margin-left: auto; }
.soul-media-meta { flex: 1; display: flex; align-items: center; gap: 8px; }
.soul-media-meta .muted { color: #8a8699; }
</style>

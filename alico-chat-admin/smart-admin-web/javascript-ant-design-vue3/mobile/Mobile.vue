<script setup>
import { computed, ref, onUnmounted } from 'vue';
import QRCode from 'ant-design-vue/es/qrcode';
import { voiceMesh } from './voice';

const portal=location.pathname.replace(/\/$/,'').split('/').pop();
const partner=['guild','channel'].includes(portal);
const partnerData=ref(null), guildId=ref('');
const tabs = ['发现','消息','语音房','我的'];
const home = ref(null), tab = ref('发现'), error = ref(''), busy = ref(false);
const peer = ref(null), messages = ref([]), gate = ref(null), draft = ref(''), search = ref('');
const rooms = ref([]), room = ref(null), title = ref(''), locked = ref(false), code = ref(''), chat = ref('');
const self = computed(() => room.value?.members.find(m => m.uid === uid));
const candidates = computed(() => home.value.users.filter(u =>
  !home.value.hub.relations.some(r => r.uid === u.uid && r.kind === 'block') &&
  (tab.value !== '消息' || u.lastId != null) &&
  [u.name,u.city,u.interests].join(' ').includes(search.value.trim())));
let token, uid, mesh, timer, polling = false;
const recording = ref(false);
let recorder, timeout;
function stopRecording() {
  if (recorder?.state === 'recording') recorder.stop();
  clearTimeout(timeout);
  recording.value = false;
}
async function attach(file, audio=false) {
  if (!file) return;
  const video = file.type.startsWith('video/');
  const clip = audio || video;
  if (clip && file.size > 921600) throw Error('音视频不能超过 900 KB');
  const form = new FormData();
  form.append('peer',peer.value.uid);
  form.append('target','chat');
  form.append('file',file);
  const res=await fetch('/api/local/media'+(clip?'/clip':''),{method:'POST',headers:{Authorization:'Bearer '+token},body:form});
  if(!res.ok) throw Error('发送失败，请检查文件格式、大小及功能开关');
  await thread(peer.value);
}
async function record() {
  if(recording.value){stopRecording();return;}
  if(!window.MediaRecorder?.isTypeSupported('audio/webm') || !navigator.mediaDevices) throw Error('当前浏览器不支持 WebM 录音');
  const stream=await navigator.mediaDevices.getUserMedia({audio:true});
  const recipient=peer.value.uid;
  try {
    const chunks=[];
    recorder=new MediaRecorder(stream,{mimeType:'audio/webm'});
    recorder.ondataavailable=e=>chunks.push(e.data);
    recorder.onstop=()=>{
      stream.getTracks().forEach(track=>track.stop());
      recording.value=false;
      if(peer.value?.uid===recipient && chunks.length && !busy.value && confirm('发送这条语音？')) {
        run(()=>attach(new File(chunks,'voice.webm',{type:'audio/webm'}),true));
      }
    };
    recorder.start();
    recording.value=true;
    timeout=setTimeout(stopRecording,30000);
  } catch(e) {stream.getTracks().forEach(track=>track.stop());throw e;}
}
const nonce = () => String(Date.now()) + String(crypto.getRandomValues(new Uint32Array(1))[0]);
async function api(path, data) {
  const res = await fetch('/api' + path, {
    method: data ? 'POST' : 'GET',
    headers: token ? { Authorization: 'Bearer ' + token } : {},
    body: data ? new URLSearchParams(data) : undefined,
  });
  const result = await res.json();
  if(res.status===401){
    disconnect();
    token=null;
    home.value=null;
    peer.value=null;
    releaseImages();
    stopRecording();
    throw Error('登录已过期，请重新登录');
  }
  if (!res.ok) throw Error(result.message || '请求失败，请重试');
  return result;
}
async function run(fn) {
  if (busy.value) return;
  busy.value = true;
  error.value = '';
  try { await fn(); } catch (e) { error.value = e.message; }
  finally { busy.value = false; }
}
async function refresh() {
  home.value = await api('/local/home');
  if(partner) partnerData.value = await api('/local/partners/'+portal);
}
async function membership(op,peer) {
  if(op==='apply' && !confirm('入会后，公会可查看入会后的聊天收益和已结束通话时长，确认申请？')) return;
  await api('/local/partners/guild',{op,peer});
  await refresh();
}
async function login(n) {
  const res = await api('/login', {deviceId:'local-0' + n});
  if (!res.data?.token) throw Error(res.message || '登录失败');
  uid = res.data.userId;
  token = res.data.token;
  await refresh();
}
function releaseImages() {
  for(const row of messages.value) { if(row.image) URL.revokeObjectURL(row.image); if(row.player) URL.revokeObjectURL(row.player); }
}
async function change(next) {
  await refresh();
  stopRecording();
  if (next === '语音房') rooms.value = await api('/local/rooms');
  tab.value = next;
  search.value = '';
  releaseImages();
  peer.value = null;
  draft.value = '';
}
async function thread(u) {
  const info = await api('/local/chat/session?peer=' + u.uid);
  const rows = info.locked ? [] : await api('/local/thread?peer=' + u.uid);
  for(const row of rows) {
    if (row.clip && !row.locked) {
      const clip=await fetch('/api/local/media/clip/'+encodeURIComponent(row.clip),{headers:{Authorization:'Bearer '+token}});
      if(clip.ok) row.player=URL.createObjectURL(await clip.blob());
    }
    if(row.media && !row.locked) {
      const photo = await fetch('/api/local/media/'+encodeURIComponent(row.media),{headers:{Authorization:'Bearer '+token}});
      if(photo.ok) row.image = URL.createObjectURL(await photo.blob());
    }
  }
  releaseImages();
  gate.value = info;
  peer.value = u;
  messages.value = rows.reverse();
}
async function send() {
  const value = draft.value.trim();
  if (!value) return;
  await api('/local/action',{ kind:'聊天', peer:peer.value.uid, requestId:nonce(), value });
  draft.value = '';
  await thread(peer.value);
}
async function unlock(m) {
  const expectedPrice = m ? m.price : gate.value.peerPrice;
  if (!confirm('确认支付 ' + expectedPrice + ' 金币' + (m ? '解锁单条消息？' : '进入私聊？'))) return;
  await api('/local/chat/' + (m ? 'unlock' : 'session/unlock'), {
    ...(m ? { messageId:m.id } : { peer:peer.value.uid }), expectedPrice, requestId:nonce(),
  });
  await thread(peer.value);
  await refresh();
}
const roomApi = (op, params={}) => api('/local/rooms',{room:room.value?.id || '', op, ...params});
function disconnect() {
  clearInterval(timer);
  mesh?.close();
  room.value = null;
  chat.value = '';
}
async function poll() {
  if (busy.value || polling || !room.value) return;
  polling = refreshRoom();
  try { await polling; } finally { polling = false; }
}
async function refreshRoom() {
  const id = room.value.id;
  try {
    const state = await roomApi('poll');
    if (room.value?.id !== id) return;
    room.value = state;
    await mesh.sync(state);
  } catch (e) {
    if (room.value?.id === id) {
      disconnect();
      error.value = e.message;
    }
  }
}
async function join(id) {
  const info = await api('/local/rooms',{op:'join',room:id});
  room.value = info;
  mesh = voiceMesh(uid,(op,peer,text) => api('/local/rooms',{op,room:id,peer,text}));
  timer = setInterval(poll,1200);
}
async function create() {
  const created = await roomApi('create',{text:title.value,locked:locked.value});
  title.value = '';
  await join(created.id);
}
async function action(op, peer=0) {
  if (polling) await polling;
  if (!room.value) return;
  if (op === 'down') mesh.stop();
  const current = room.value.id;
  try {
    if (op === 'up') await mesh.start();
    const state = await roomApi(op,{peer,text:op === 'say' ? chat.value : ''});
    if (room.value?.id !== current) { mesh.close(); return; }
    if (op === 'leave') { disconnect(); await change('语音房'); return; }
    if (op === 'say') chat.value = '';
    room.value = state;
  } catch (e) {
    if (op === 'up') mesh.stop();
    throw e;
  }
}
const name = id => id===uid ? '我' : home.value.users.find(u=>u.uid===id)?.name || '用户 '+id;
function windowExit() { window.location.reload(); }
function exit() {
  peer.value=null;
  stopRecording();
  if (room.value) fetch('/api/local/rooms',{method:'POST',headers:{Authorization:'Bearer '+token},
    body:new URLSearchParams({op:'leave',room:room.value.id}),keepalive:true}).catch(()=>{error.value='连接中断，房间席位将在超时后释放';});
  releaseImages();
  disconnect();
}
window.addEventListener('pagehide',exit);
onUnmounted(()=>{window.removeEventListener('pagehide',exit);exit();});
</script>

<template>
  <main :inert="busy" :aria-busy="busy">
    <header><strong>✦ AlicoChat</strong><small>本地体验 · 测试账号</small></header>
    <p role="alert" v-if="error">{{error}}</p>
    <section v-if="!home">
      <h1>想聊点什么？</h1>
      <p>仅供成年测试人员使用。资料、聊天与 APP 共享，禁止提交真实证件或支付信息。</p>
      <button v-for="n in [1,2]" :key="n" @click="run(()=>login(n))">登录测试账号 {{n}}</button>
    </section>
    <template v-else>
      <section v-if="partner">
        <h2>{{portal==='guild'?'公会管理':'推广渠道'}} · {{home.profile.name}}</h2>
        <button @click="run(refresh)">刷新</button><button @click="windowExit">退出当前页面</button>
        <template v-if="portal==='channel' && partnerData">
          <p>专属邀请码 {{home.hub.invite.code}}</p>
          <QRCode :value="home.hub.invite.code" bg-color="white" color="black"/>
          <article>邀请 {{partnerData.summary.invited}} 人 · 模拟充值 {{partnerData.summary.paying}} 人
            <p>{{partnerData.summary.orders}} 笔，模拟金额 {{partnerData.summary.simulatedYuan}} 元</p>
          </article>
          <h3>最近 30 个有绑定记录的日期</h3>
          <p v-if="!partnerData.days.length">暂无邀请记录</p>
          <p v-for="row in partnerData.days" :key="row.day">{{row.day}} · {{row.joins}} 人</p>
        </template>
        <template v-if="portal==='guild' && partnerData">
          <p>公会 ID 使用公会申请人的用户 ID，本账号 ID 为 {{uid}}。此页不结算或打款。</p>
          <p v-if="!partnerData.anchor && !partnerData.manager">请在 APP 的交友与服务中申请主播或公会，等待平台审核。</p>
          <form v-if="partnerData.anchor && !partnerData.mine.length" @submit.prevent="run(()=>membership('apply',guildId))">
            <input required type="number" min="1" placeholder="公会 ID" v-model="guildId"><button>申请入会</button>
          </form>
          <article v-for="m in partnerData.mine" :key="m.uid">{{m.name}} · {{m.kind==='guild'?'已入会':'待审核'}}
            <button @click="run(()=>membership(m.kind==='guild'?'leave':'cancel',m.uid))">{{m.kind==='guild'?'退出公会':'撤回申请'}}</button>
          </article>
          <h3 v-if="partnerData.manager">成员与申请 · 按入会后聊天收入排序</h3>
          <p v-if="partnerData.manager && !partnerData.members.length">暂无成员或申请</p>
          <article v-for="m in partnerData.members" :key="m.uid">{{m.name}} · ID {{m.uid}}
            <template v-if="m.kind==='guildApply'">
              <button @click="run(()=>membership('accept',m.uid))">同意</button>
              <button @click="run(()=>membership('reject',m.uid))">拒绝</button>
            </template>
            <template v-else>
              <p>聊天收入 {{m.earned}} 金币 · 通话 {{m.callSeconds}} 秒</p>
              <button @click="run(()=>membership('remove',m.uid))">移出公会</button>
            </template>
          </article>
        </template>
      </section>
      <template v-else>
      <nav v-if="!room"><button v-for="t in tabs" :key="t" :class="{chosen:tab===t}" @click="run(()=>change(t))">{{t}}</button></nav>
      <section v-if="peer">
        <h2>{{peer.name}}</h2>
        <button @click="run(()=>thread(peer))">刷新消息</button>
        <button v-if="gate.locked" @click="run(()=>unlock())">支付 {{gate.peerPrice}} 金币进入</button>
        <template v-else>
          <p v-for="m in messages" :key="m.id"><b>{{name(m.sender)}}</b> {{m.body}}
            <audio v-if="m.player && m.body==='[语音]'" controls :src="m.player"></audio>
            <video v-else-if="m.player" controls playsinline :src="m.player"></video>
            <img v-if="m.image"  :src="m.image" alt="聊天图片">
            <button v-if="m.locked"  @click="run(()=>unlock(m))">{{m.price}} 金币解锁</button>
          </p>
          <label>图片或短视频<input type="file" accept="image/jpeg,image/png,video/webm" @change="run(()=>attach($event.target.files[0]))"></label>
          <small>短视频仅支持 900 KB 以内 WebM</small>
          <button @click="run(record)">{{recording?'结束录音':'录语音'}}</button>
          <form @submit.prevent="run(send)"><input v-model="draft" maxlength="500" placeholder="写消息"><button :disabled="busy||!draft.trim()">发送</button></form>
        </template>
      </section>
      <template v-else-if="tab==='发现'||tab==='消息'">
        <input v-model="search" placeholder="搜索昵称、城市或兴趣">
        <p v-if="!candidates.length">暂无匹配，换个关键词试试。</p>
        <article v-for="u in candidates" :key="u.uid">
          <strong>{{u.name}} {{u.member ? '♛ VIP':''}}</strong>
          <p>{{tab==='消息' ? u.lastText : [u.city,u.interests,u.bio].filter(Boolean).join(' · ')}}</p>
          <button @click="run(()=>thread(u))">聊一聊</button>
        </article>
      </template>
      <section v-else-if="tab==='我的'">
        <h2>{{home.profile.name}} · {{home.gold}} 金币</h2>
        <template v-if="home.hub.features.includes('invite')">
          <p>邀请码 {{home.hub.invite.code}} · 扫码获取邀请码</p>
          <QRCode :value="home.hub.invite.code" bg-color="white" color="black" />
        </template>
        <h3>近期账单</h3>
        <p v-for="r in home.ledger" :key="r.ref">{{r.kind}} · {{r.amount}} 金币</p>
        <button @click="run(refresh)">刷新资料</button><button @click="windowExit">退出当前页面</button>
      </section>
      <section v-else-if="!room">
        <h2>语音房</h2>
        <p>最多 6 人，按在房人数排序。房主退出后房间关闭。私密房请仅向受邀者分享房间码。</p>
        <form @submit.prevent="run(create)"><input maxlength="30" v-model="title" placeholder="房间名称"><label><input type="checkbox" v-model="locked">私密房</label><button :disabled="!title.trim()">创建</button></form>
        <form @submit.prevent="run(()=>join(code.trim()))"><input v-model="code" placeholder="输入房间码"><button :disabled="!code.trim()">加入</button></form>
        <article v-for="r in rooms" :key="r.id">{{r.title}} · {{r.size}} 人 <button @click="run(()=>join(r.id))">进入</button></article>
      </section>
      <section v-else>
        <h2>{{room.title}} · {{room.size}} 人</h2>
        <p>房间码 <code>{{room.id}}</code></p>
        <button :disabled="self.muted" @click="run(()=>action(self.mic?'down':'up'))">{{self.muted?'已禁麦':self.mic?'下麦':self.invited?'接受上麦邀请':'上麦'}}</button>
        <button @click="run(()=>mesh.listen())">播放语音</button>
        <button @click="run(()=>action('leave'))">{{uid===room.host?'结束房间':'离开房间'}}</button>
        <article v-for="m in room.members" :key="m.uid">{{name(m.uid)}} · {{m.uid===room.host?'房主':m.manager?'管理员':'成员'}} · {{m.mic?'发言中':'听众'}}
          <div v-if="uid!==m.uid && (uid===room.host || (self.manager && !m.manager && m.uid!==room.host))">
            <button @click="run(()=>action(m.mic?'lower':'invite',m.uid))">{{m.mic?'请下麦':'邀请上麦'}}</button>
            <button @click="run(()=>action(m.muted?'unmute':'mute',m.uid))">{{m.muted?'解除禁麦':'禁麦'}}</button>
            <button v-if="uid===room.host" @click="run(()=>action(m.manager?'unmanage':'manage',m.uid))">{{m.manager?'撤销管理员':'设为管理员'}}</button>
          </div>
        </article>
        <p v-for="(m,i) in room.messages" :key="i"><b>{{name(m.uid)}}</b> {{m.body}}</p>
        <form @submit.prevent="run(()=>action('say'))"><input v-model="chat" maxlength="300" placeholder="公屏消息"><button :disabled="!chat.trim()">发送</button></form>
      </section>
      </template>
    </template>
  </main>
</template>

<template>
  <a-space class="soul-admin" direction="vertical">
    <a-alert message="按北京时间曝光日归属，仅含开启统计且已曝光的数据。点击率为点击量 ÷ 曝光量，导出包含全部筛选结果。"/>
    <AAdReportFilter>
    <a-space wrap>
      <a-range-picker v-model:value="range" value-format="YYYY-MM-DD" :allow-clear="false"/>
      <a-button v-for="n in [1,7,30]" :key="n" :type="isRecent(n)?'primary':'default'" @click="range=recent(n)">{{n===1?'今天':'近'+n+'天'}}</a-button>
    </a-space>
    <a-space wrap>
      <a-select aria-label="广告位" v-model:value="slot" @change="pos=undefined">
        <a-select-option value="">全部广告位</a-select-option>
        <a-select-option v-for="(name,key) in placements" :key="key" :value="key">{{name}}</a-select-option>
      </a-select>
      <a-select aria-label="广告计划" v-model:value="pos" :disabled="!slot" allow-clear placeholder="全部计划" :options="plans"/>
      <a-radio-group v-model:value="groupBy" button-style="solid">
        <a-radio-button v-for="(name,key) in modes" :key="key" :value="key">{{name}}</a-radio-button>
      </a-radio-group>
      <a-button type="primary" :loading="busy" @click="query">查询</a-button>
      <a-button @click="reset">重置</a-button>
      <AAdReportExport :disabled="!rows.length || busy" @export="download" />
    </a-space>
    <a-space wrap>
      <span>表格与导出</span>
      <a-checkbox-group v-model:value="metrics">
        <a-checkbox v-for="(name,key) in labels" :key="key" :value="key"
          :disabled="metrics.length===1 && metrics[0]===key">{{name}}</a-checkbox>
      </a-checkbox-group>
      <span>点击率小数位</span>
      <a-radio-group v-model:value="digits" :options="[0,1,2,3].map(value=>({label:String(value),value}))"/>
    </a-space>
    </AAdReportFilter>
    <a-alert v-if="error" type="error" :message="error">
      <template #action><a-button @click="query">重试</a-button></template>
    </a-alert>
    <template v-else>
      <div class="soul-report-metrics">
        <div class="soul-report-metric"><div class="lbl">总曝光量</div><div class="num">{{ total.impressions.toLocaleString() }}</div></div>
        <div class="soul-report-metric"><div class="lbl">总点击量</div><div class="num">{{ total.clicks.toLocaleString() }}</div></div>
        <div class="soul-report-metric accent"><div class="lbl">整体点击率</div><div class="num">{{ rate(total) }}</div></div>
      </div>
      <a-card :loading="busy" class="soul-table-card" :bordered="false">
        <a-table :key="groupBy" row-key="id" :columns="columns" :data-source="rows"
          :pagination="{showSizeChanger:true}" :scroll="{x:'max-content'}" :locale="{emptyText:'所选范围暂无曝光数据'}"/>
      </a-card>
    </template>
  </a-space>
</template>
<script setup>
import {computed,ref,watch} from 'vue';
import {getRequest} from '/@/lib/axios.js';
import { AAdReportFilter, AAdReportExport } from '/@/components/soul';

const props=defineProps({placements:Object,ads:Array});
const modes={detail:'每日明细',date:'按日期',slot:'按广告位',plan:'按计划'};
function isRecent(days){const r=recent(days);return range.value?.[0]===r[0]&&range.value?.[1]===r[1];}
function recent(days) {
  const now=Date.now()+8*3600000;
  return [days-1,0].map(offset=>new Date(now-offset*86400000).toISOString().slice(0,10));
}
const range=ref(recent(7)), slot=ref(''), pos=ref(), groupBy=ref('detail');
const labels={impressions:'曝光量',clicks:'点击量',ctr:'点击率'};
const metrics=ref(Object.keys(labels)), digits=ref(2);
const rows=ref([]), busy=ref(false), error=ref('');
const plans=computed(()=>props.ads.filter(a=>a.slot===slot.value && a.revision>=0)
  .map(a=>({label:'计划 '+a.pos+(a.caption?' · '+a.caption:''),value:a.pos})));
function reset() {
  metrics.value=Object.keys(labels);
  digits.value=2;
  slot.value='';
  pos.value=undefined;
  groupBy.value='detail';
  range.value=recent(7);
}
const total=computed(()=>rows.value.reduce((sum,r)=>({
  impressions:sum.impressions+r.impressions,clicks:sum.clicks+r.clicks
}),{impressions:0,clicks:0}));
const rate=r=>r.impressions?(100*r.clicks/r.impressions).toFixed(digits.value)+'%':'—';
const columns=computed(()=>{
  const mode=groupBy.value;
  const list=[];
  if(mode==='detail' || mode==='date') list.push({title:'日期',dataIndex:'date',sorter:(a,b)=>a.date.localeCompare(b.date)});
  if(mode!=='date') list.push({title:'广告位',dataIndex:'label'});
  if(mode==='detail' || mode==='plan') list.push({title:'广告计划',dataIndex:'plan'});
  return list.concat([
    {title:'曝光量',dataIndex:'impressions',sorter:(a,b)=>a.impressions-b.impressions},
    {title:'点击量',dataIndex:'clicks',sorter:(a,b)=>a.clicks-b.clicks},
    {title:'点击率',dataIndex:'ctr',customRender:({record})=>rate(record),sorter:(a,b)=>a.clicks/a.impressions-b.clicks/b.impressions}
  ].filter(c=>metrics.value.includes(c.dataIndex)));
});
let sequence=0;
async function query() {
  const id=++sequence;
  busy.value=true;
  error.value='';
  rows.value=[];
  try {
    const [start,end]=range.value;
    const {data}=await getRequest('/localShop/adReport',{start,end,slot:slot.value,pos:pos.value,groupBy:groupBy.value});
    if(id!==sequence) return;
    rows.value=data.map((r,index)=>({
      ...r,id:index,label:props.placements[r.slot],plan:'计划 '+r.pos,
      impressions:Number(r.impressions),clicks:Number(r.clicks)
    }));
  } catch(e) {
    if(id===sequence) error.value=e.data?.msg || '报表加载失败，请重试';
  } finally {
    if(id===sequence) busy.value=false;
  }
}
watch([range,slot,pos,groupBy],query,{immediate:true});
function download() {
  const fields=columns.value;
  const lines=[fields.map(c=>c.title).join(',')];
  for(const row of rows.value) lines.push(fields.map(c=>c.dataIndex==='ctr'?rate(row):row[c.dataIndex]).join(','));
  const link=document.createElement('a');
  link.href=URL.createObjectURL(new Blob(['\uFEFF',lines.join('\r\n')],{type:'text/csv;charset=utf-8'}));
  link.download=['广告报表',...range.value,slot.value || '全部',pos.value || '全部',modes[groupBy.value]].join('_')+'.csv';
  link.click();
  setTimeout(()=>URL.revokeObjectURL(link.href),1000);
}
</script>

<style scoped lang="less">
.soul-admin {
  :deep(.ant-table-thead > tr > th) {
    background: #f7f5fb !important;
    color: #5d596b;
    font-weight: 600;
  }
  :deep(.ant-btn-primary) {
    background: linear-gradient(135deg, #ff8ea3, #f26f8d);
    border: none;
  }
  :deep(.ant-card) {
    border-radius: 14px;
  }
  :deep(.ant-radio-button-wrapper-checked) {
    border-color: #e4576d;
    color: #e4576d;
  }
}
.soul-report-metrics {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 12px;
  margin-bottom: 12px;
}
.soul-report-metric {
  background: #fff;
  border: 1px solid #eeeaf5;
  border-radius: 14px;
  padding: 16px 18px;
  box-shadow: 0 1px 2px rgba(20,19,26,.04);
}
.soul-report-metric .lbl { color: #8a8699; font-size: 12px; }
.soul-report-metric .num { font-size: 28px; font-weight: 700; color: #1f1b2d; margin-top: 4px; }
.soul-report-metric.accent .num { color: #e4576d; }
.soul-table-card { margin-top: 0; }
</style>

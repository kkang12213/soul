<template>
  <a-alert
    v-if="cap != null"
    class="a-list-cap"
    type="info"
    show-icon
    :message="'当前仅加载最近 ' + cap + ' 条，不是全部数据。真分页接口就绪前请以此为准。'"
  />
</template>
<script setup>
defineProps({
  cap: { type: [Number, null], default: null },
});
</script>
<style scoped>
.a-list-cap {
  margin-bottom: 12px;
}
</style>

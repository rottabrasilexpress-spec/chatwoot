<script setup>
// The new icon as it stands on the phone, for the tour of the updates.
const ICON = '/brand-assets/app/icon-512.png?v=2';
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="aid">
    <figure class="aid__app">
      <img :src="ICON" alt="" width="104" height="104" />
      <figcaption>RottaChat</figcaption>
    </figure>
  </div>
</template>

<style scoped>
.aid {
  display: grid;
  place-items: center;
  padding: 40px 24px 32px;
  border-radius: 14px;
  background: linear-gradient(160deg, #7f9488, #3f4d4b);
}
.aid__app {
  display: grid;
  justify-items: center;
  gap: 8px;
  margin: 0;
}
.aid__app img {
  filter: drop-shadow(0 8px 16px rgb(0 0 0 / 28%));
}
.aid__app figcaption {
  color: #fff;
  font-size: 14px;
  font-weight: 500;
  text-shadow: 0 1px 3px rgb(0 0 0 / 40%);
}
</style>

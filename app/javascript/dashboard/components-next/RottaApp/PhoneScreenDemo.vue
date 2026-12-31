<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';

// The two screens of the phone that changed, for the tour of the updates.
// Invented clients.
defineProps({
  screen: { type: String, required: true },
});
const ROWS = [
  ['MT', 'Marina Teste', 'Oi, bom dia! Queria um orçamento'],
  ['OL', 'Otávio Lemos', 'Fechado! Vou mandar os documentos'],
  ['SP', 'Sônia Prado', 'Quanto fica com montagem?'],
];
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="psd">
    <div class="psd__phone">
      <template v-if="screen === 'list'">
        <b class="psd__title">Conversas</b>
        <span class="psd__search">
          Pesquisar conversas <Icon icon="i-lucide-search" />
        </span>
        <p v-for="[initials, name, text] in ROWS" :key="name" class="psd__row">
          <i>{{ initials }}</i>
          <span>
            <b>{{ name }}</b>
            <small>{{ text }}</small>
          </span>
        </p>
        <div class="psd__foot">
          <span class="psd__round"><Icon icon="i-lucide-menu" /></span>
          <span class="psd__pill"><Icon icon="i-lucide-bell" /> 3 avisos</span>
          <span class="psd__round"><Icon icon="i-woot-captain" /></span>
        </div>
      </template>
      <template v-else>
        <b class="psd__title">Otávio Lemos</b>
        <div class="psd__talk">
          <span>Fechado! Vou mandar os documentos agora</span>
          <span class="is-ours">Combinado, fico no aguardo</span>
        </div>
        <div class="psd__box">
          <small>Mensagem</small>
          <div class="psd__tools">
            <Icon icon="i-ph-smiley-sticker" />
            <Icon icon="i-ph-plus" />
            <Icon icon="i-ph-text-aa" />
            <span class="psd__mic"><Icon icon="i-ph-microphone-fill" /></span>
            <span class="psd__send">
              <Icon icon="i-ph-paper-plane-right-fill" />
            </span>
          </div>
        </div>
      </template>
    </div>
  </div>
</template>

<style scoped>
.psd {
  display: grid;
  place-items: center;
  padding: 16px;
}

.psd__phone {
  display: flex;
  flex-direction: column;
  gap: 8px;
  width: min(270px, 100%);
  height: 330px;
  padding: 18px 12px 12px;
  color: rgb(var(--slate-12));
  background: rgb(var(--surface-1));
  border: 5px solid #2b2622;
  border-radius: 30px;
}

.psd__title {
  font-size: 15px;
}

.psd__search {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 7px 10px;
  font-size: 12px;
  color: rgb(var(--slate-11));
  background: rgb(var(--slate-12) / 0.06);
  border-radius: 10px;
}

.psd__row {
  display: flex;
  gap: 8px;
  align-items: center;
  margin: 0;
}

.psd__row i {
  display: grid;
  flex: 0 0 32px;
  height: 32px;
  place-items: center;
  font-size: 11px;
  font-style: normal;
  background: rgb(var(--slate-12) / 0.1);
  border-radius: 999px;
}

.psd__row > span {
  min-width: 0;
}

.psd__row b,
.psd__row small {
  display: block;
  overflow: hidden;
  font-size: 12px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.psd__row small {
  color: rgb(var(--slate-11));
}

.psd__foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-top: auto;
}

.psd__round,
.psd__pill {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  justify-content: center;
  height: 36px;
  font-size: 12px;
  font-weight: 600;
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: 0 2px 10px rgb(40 25 15 / 0.2);
}

.psd__round {
  width: 36px;
  font-size: 15px;
}

.psd__pill {
  padding: 0 14px;
}

.psd__talk {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 6px;
  justify-content: flex-end;
  font-size: 12px;
}

.psd__talk span {
  align-self: flex-start;
  max-width: 85%;
  padding: 7px 10px;
  background: rgb(var(--solid-1));
  border-radius: 12px;
}

.psd__talk .is-ours {
  align-self: flex-end;
  background: rgb(var(--teal-9) / 0.18);
}

.psd__box {
  padding: 10px;
  background: rgb(var(--solid-1));
  border: 1px solid rgb(var(--slate-12) / 0.12);
  border-radius: 14px;
}

.psd__box small {
  font-size: 12px;
  color: rgb(var(--slate-11));
}

.psd__tools {
  display: flex;
  gap: 12px;
  align-items: center;
  margin-top: 10px;
  font-size: 17px;
}

.psd__mic,
.psd__send {
  display: grid;
  width: 32px;
  height: 32px;
  place-items: center;
  font-size: 15px;
  border-radius: 999px;
}

.psd__mic {
  margin-left: auto;
  color: #fff;
  background: rgb(var(--teal-9));
}

.psd__send {
  background: rgb(var(--slate-12) / 0.08);
}
</style>

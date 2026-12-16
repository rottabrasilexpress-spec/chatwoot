<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
// WhatsApp never hands "view once" media to linked devices (the API is one),
// so only the notice arrives. Say so plainly instead of the raw error text.
import BaseBubble from './Base.vue';
</script>

<template>
  <BaseBubble class="rotta-view-once" data-bubble-name="view-once">
    <span class="rotta-view-once__icon" aria-hidden="true">1</span>
    <span class="min-w-0">
      <span class="rotta-view-once__title">Mídia de visualização única</span>
      <span class="rotta-view-once__text">
        O WhatsApp só deixa abrir esse tipo de mídia no celular da Rotta. Para
        ouvir ou ver de novo aqui, peça ao cliente para reenviar sem a
        visualização única.
      </span>
    </span>
  </BaseBubble>
</template>

<style scoped>
.rotta-view-once {
  display: flex;
  align-items: flex-start;
  gap: 0.625rem;
  max-width: 22rem;
  padding: 0.625rem 0.875rem 0.75rem;
}

/* The WhatsApp "view once" mark: a dashed ring with a 1 inside */
.rotta-view-once__icon {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  margin-top: 0.125rem;
  border: 1.5px dashed currentColor;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 700;
  color: rgb(var(--slate-11));
}

.rotta-view-once__title {
  display: block;
  font-size: 0.875rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
}

.rotta-view-once__text {
  display: block;
  margin-top: 0.125rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: rgb(var(--slate-11));
}
</style>

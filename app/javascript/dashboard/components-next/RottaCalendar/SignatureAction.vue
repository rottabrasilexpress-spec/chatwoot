<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';

// One thing that can be done, big enough to read: what it is and what happens.
defineProps({
  icon: { type: String, required: true },
  label: { type: String, required: true },
  hint: { type: String, required: true },
  main: { type: Boolean, default: false },
  loading: { type: Boolean, default: false },
});
</script>

<template>
  <button type="button" class="cal-act" :class="{ 'is-main': main }">
    <span class="cal-act__icon">
      <Icon
        :icon="loading ? 'i-lucide-loader-circle' : icon"
        :class="{ 'animate-spin': loading }"
      />
    </span>
    <span class="cal-act__text">
      <b>{{ label }}</b>
      <small>{{ hint }}</small>
    </span>
  </button>
</template>

<style scoped>
.cal-act {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  min-height: 3.125rem;
  padding: 0.4375rem 0.75rem 0.4375rem 0.5rem;
  color: var(--f-ink);
  text-align: left;
  background: var(--f-field);
  border: 0;
  border-radius: 0.875rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
  transition:
    transform 120ms ease-out,
    background-color 150ms ease;
}

.cal-act:active:not(:disabled) {
  transform: scale(0.98);
}

.cal-act:disabled {
  cursor: default;
  opacity: 0.62;
}

.cal-act__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.125rem;
  height: 2.125rem;
  font-size: 1.125rem;
  color: var(--f-accent);
  background: var(--f-card);
  border-radius: 0.625rem;
}

.cal-act__text {
  display: grid;
  min-width: 0;
  line-height: 1.25;
}

.cal-act__text b {
  font-size: var(--t-md);
  font-weight: 650;
}

.cal-act__text small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-act.is-main {
  color: #fff;
  background: linear-gradient(180deg, #37825d, #296c4b);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.2),
    0 1px 2px rgb(20 70 45 / 0.3);
}

.cal-act.is-main .cal-act__icon {
  color: #fff;
  background: rgb(255 255 255 / 0.18);
}

.cal-act.is-main small {
  color: #fff;
}

.cal-act.is-main:disabled {
  opacity: 0.8;
}

@media (hover: hover) and (pointer: fine) {
  .cal-act:hover:not(:disabled) {
    filter: brightness(0.97);
  }
}
</style>

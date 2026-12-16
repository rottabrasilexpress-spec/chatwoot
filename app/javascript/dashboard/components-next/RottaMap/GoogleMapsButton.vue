<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { openRouteMap } from 'dashboard/helper/rottaRouteMap';

// The Google Maps shortcut used across the chat: the pin in Google's colours
// and a label. It opens the floating map window with the client's route
// (or a single address).
const props = defineProps({
  origin: { type: String, default: '' },
  destination: { type: String, default: '' },
  title: { type: String, default: '' },
  label: { type: String, default: 'Google Maps' },
  // 'pill' (logo + text), 'icon' (logo only, round)
  variant: { type: String, default: 'pill' },
});

const ready = computed(() => Boolean(props.origin || props.destination));
const hint = computed(() => {
  if (!ready.value) return 'Preencha a origem e o destino no perfil';
  return props.origin && props.destination
    ? 'Ver a rota no Google Maps'
    : 'Ver o endereço no Google Maps';
});

const open = event => {
  event?.stopPropagation();
  openRouteMap({
    origin: props.origin,
    destination: props.destination,
    title: props.title,
  });
};
</script>

<template>
  <button
    type="button"
    class="rotta-gmaps"
    :class="`rotta-gmaps--${variant}`"
    :disabled="!ready"
    :title="hint"
    :aria-label="hint"
    @click="open"
  >
    <svg
      class="rotta-gmaps__logo"
      viewBox="0 0 92.3 132.3"
      aria-hidden="true"
      focusable="false"
    >
      <path
        fill="#1a73e8"
        d="M60.2 2.2C55.8.8 51 0 46.1 0 32 0 19.3 6.4 10.8 16.5l21.8 18.3L60.2 2.2z"
      />
      <path
        fill="#ea4335"
        d="M10.8 16.5C4.1 24.5 0 34.9 0 46.1c0 8.7 1.7 15.7 4.6 22l28-33.3-21.8-18.3z"
      />
      <path
        fill="#4285f4"
        d="M46.2 28.5c9.8 0 17.7 7.9 17.7 17.7 0 4.3-1.6 8.3-4.2 11.4 0 0 13.9-16.6 27.5-32.7-5.6-10.8-15.3-19-27-22.7L32.6 34.8c3.3-3.8 8.1-6.3 13.6-6.3"
      />
      <path
        fill="#fbbc04"
        d="M46.2 63.8c-9.8 0-17.7-7.9-17.7-17.7 0-4.3 1.5-8.3 4.1-11.3l-28 33.3c4.8 10.6 12.8 19.2 21 29.9l34.1-40.6c-3.3 3.9-8.1 6.4-13.5 6.4"
      />
      <path
        fill="#34a853"
        d="M59.1 109.2c15.4-24.1 33.3-35 33.3-63 0-7.7-1.9-14.9-5.2-21.3L25.6 98c2.6 3.4 5.3 7.3 7.9 11.3 9.4 14.5 6.8 23.1 12.8 23.1s3.4-8.7 12.8-23.2"
      />
    </svg>
    <span v-if="variant === 'pill'" class="rotta-gmaps__text">{{ label }}</span>
  </button>
</template>

<style scoped>
.rotta-gmaps {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  font-family:
    'Google Sans',
    Roboto,
    system-ui,
    -apple-system,
    sans-serif;
  font-size: 0.8125rem;
  font-weight: 500;
  color: #3c4043;
  background: #fff;
  border-radius: 999px;
  box-shadow:
    0 1px 2px rgb(60 64 67 / 0.3),
    0 1px 3px 1px rgb(60 64 67 / 0.15);
  transition:
    box-shadow 150ms ease,
    background-color 150ms ease;
}

.rotta-gmaps--pill {
  height: 2.125rem;
  padding: 0 0.875rem 0 0.625rem;
}

.rotta-gmaps--icon {
  width: 2rem;
  height: 2rem;
}

.rotta-gmaps:hover:not(:disabled) {
  background: #f8fafd;
  box-shadow:
    0 1px 3px rgb(60 64 67 / 0.3),
    0 4px 8px 3px rgb(60 64 67 / 0.15);
}

.rotta-gmaps:active:not(:disabled) {
  background: #eef3fd;
}

.rotta-gmaps:focus-visible {
  outline: 2px solid #1a73e8;
  outline-offset: 2px;
}

.rotta-gmaps:disabled {
  cursor: not-allowed;
  opacity: 0.5;
}

.rotta-gmaps__logo {
  width: 0.875rem;
  height: 1.25rem;
}

.rotta-gmaps--icon .rotta-gmaps__logo {
  width: 0.8125rem;
  height: 1.125rem;
}

.rotta-gmaps__text {
  white-space: nowrap;
}

:global(.dark) .rotta-gmaps {
  color: #e8eaed;
  background: #303134;
  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.12);
}

:global(.dark) .rotta-gmaps:hover:not(:disabled) {
  background: #3c4043;
}
</style>

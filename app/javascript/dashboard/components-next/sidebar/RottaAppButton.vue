<script setup>
import { computed, onMounted } from 'vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  isInstalled,
  openPhoneApp,
  phoneApp,
  readNotices,
} from 'dashboard/helper/phoneApp';
import { hasNews } from 'dashboard/components-next/RottaNews/newsConfig';

// "Instalar o app", at the end of the menu. Inside the installed app it is
// where the notices are.
defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['opened']);

const ASKED_KEY = 'rotta_app_notices_asked';
const { uiSettings } = useUISettings();
const inside = isInstalled();
const label = inside ? 'Avisos do app' : 'Instalar o app';
const missing = computed(() => inside && phoneApp.notices === 'off');

const open = () => {
  openPhoneApp();
  emit('opened');
};

// The first time the installed app opens, the notices are what is missing. Only
// once, and never over the news everybody has to read.
onMounted(async () => {
  await readNotices();
  if (!missing.value || hasNews(uiSettings.value)) return;
  try {
    if (window.localStorage.getItem(ASKED_KEY)) return;
    window.localStorage.setItem(ASKED_KEY, '1');
    openPhoneApp();
  } catch {
    // The button stays, with its mark.
  }
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    type="button"
    class="rotta-app-trigger"
    :class="{ 'is-collapsed': isCollapsed }"
    :title="label"
    :aria-label="missing ? `${label}, desligados` : label"
    data-testid="rotta-app-trigger"
    @click="open"
  >
    <span
      class="size-4 flex-shrink-0"
      :class="inside ? 'i-lucide-bell-ring' : 'i-lucide-smartphone'"
      aria-hidden="true"
    />
    <span v-if="!isCollapsed" class="flex-1 min-w-0 truncate text-start">
      {{ label }}
    </span>
    <i v-if="missing" aria-hidden="true" />
  </button>
</template>

<style scoped lang="scss">
.rotta-app-trigger {
  position: relative;
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem;
  font-size: 0.875rem;
  color: rgb(var(--slate-11));
  border-radius: 0.625rem;
  transition:
    color 120ms ease,
    background-color 120ms ease;

  &:active {
    background: var(--mac-press);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  &.is-collapsed {
    justify-content: center;
    width: 2.5rem;
    height: 2.5rem;
    padding: 0;
  }

  i {
    width: 0.5rem;
    height: 0.5rem;
    background: var(--rotta-accent-bottom, #a45730);
    border-radius: 999px;
  }

  &.is-collapsed i {
    position: absolute;
    top: 0.375rem;
    inset-inline-end: 0.375rem;
  }
}

@media (max-width: 767px), (pointer: coarse) {
  .rotta-app-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-app-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}
</style>

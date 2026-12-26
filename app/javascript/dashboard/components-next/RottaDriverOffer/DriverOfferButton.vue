<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { formatMoney, parseMoney } from 'dashboard/helper/driverGroup';
import { PROFILE_KEY } from 'dashboard/helper/rottaProfileDraft';

// In the left column of the client's profile: opens the freight for the driver.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['open']);
const saved = computed(() =>
  parseMoney(props.contact?.custom_attributes?.[PROFILE_KEY]?.driver_value)
);
</script>

<template>
  <button
    type="button"
    class="rotta-driver-button group mx-4 mb-4 flex min-h-[3.75rem] w-[calc(100%-2rem)] items-center gap-3 rounded-[0.875rem] border border-n-weak bg-n-solid-1 px-3 py-2.5 text-start shadow-sm transition-colors hover:bg-n-solid-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
    @click="emit('open')"
  >
    <span class="rotta-driver-button__icon" aria-hidden="true">
      <span class="i-lucide-truck size-5" />
    </span>
    <span class="min-w-0 flex-1">
      <span class="block text-sm font-semibold leading-5 text-n-slate-12">
        Frete para o motorista
      </span>
      <span class="block text-xs leading-4 text-n-slate-11">
        {{
          saved
            ? `Valor dele: ${formatMoney(saved).replace(/^R\$\s*/, 'R$ ')}`
            : 'Valor e texto pronto para copiar'
        }}
      </span>
    </span>
    <span
      class="i-lucide-chevron-right size-4 shrink-0 text-n-slate-9 transition-colors group-hover:text-n-slate-11"
      aria-hidden="true"
    />
  </button>
</template>

<style scoped>
.rotta-driver-button__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border-radius: 0.625rem;
}
</style>

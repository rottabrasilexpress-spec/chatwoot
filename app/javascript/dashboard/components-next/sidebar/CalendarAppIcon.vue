<script setup>
import { computed } from 'vue';
import { useRottaToday } from 'dashboard/composables/useRottaToday';
import { dayNumber } from 'dashboard/helper/rottaCalendar';

// The calendar of macOS and iOS, always on today's date.
const today = useRottaToday();
const number = computed(() => dayNumber(today.value));
</script>

<template>
  <span class="rotta-cal-appicon" aria-hidden="true">
    <svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
      <path
        fill="#c4574b"
        d="M0 7.4V6.6A6.6 6.6 0 0 1 6.6 0h10.8A6.6 6.6 0 0 1 24 6.6v.8z"
      />
      <path fill="#fff" opacity="0.92" d="M6.6 3.1h10.8v1.3H6.6z" />
      <text x="12" y="20.3" text-anchor="middle">{{ number }}</text>
    </svg>
  </span>
</template>

<style scoped>
.rotta-cal-appicon.rotta-cal-appicon {
  display: inline-grid;
  flex-shrink: 0;
  width: 1.125rem;
  height: 1.125rem;
  background: linear-gradient(180deg, #fff, #f3efe8);
  border-radius: 0.3125rem;
  box-shadow:
    inset 0 0 0 0.5px rgb(0 0 0 / 0.1),
    0 1px 2px rgb(60 40 25 / 0.28);
}

svg {
  display: block;
  width: 100%;
  height: 100%;
}

text {
  font-family: -apple-system, 'SF Pro Display', system-ui, sans-serif;
  font-size: 12.6px;
  font-weight: 600;
  letter-spacing: -0.4px;
  fill: #2b2622;
}
</style>

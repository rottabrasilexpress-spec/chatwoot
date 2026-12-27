<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { formatBRL } from 'dashboard/helper/rottaPayments';

// Each parcel as it is and as it would be with another total.
defineProps({
  view: { type: Object, required: true },
  amounts: { type: Object, required: true },
});
</script>

<template>
  <ul class="fin-split">
    <li
      v-for="stage in view.stages"
      :key="stage.key"
      :class="{ 'is-paid': stage.paid }"
    >
      <span>
        <span
          class="size-3.5"
          :class="stage.paid ? 'i-lucide-check' : stage.icon"
          aria-hidden="true"
        />
        {{ stage.name }}
      </span>
      <span v-if="stage.paid || amounts[stage.key] === stage.due">
        {{ formatBRL(stage.due) }}{{ stage.paid ? ', já pago' : '' }}
      </span>
      <span v-else>
        <s>{{ formatBRL(stage.due) }}</s>
        <span class="i-lucide-arrow-right size-3.5" aria-label="passa para" />
        <strong>{{ formatBRL(amounts[stage.key]) }}</strong>
      </span>
    </li>
  </ul>
</template>

<style scoped>
.fin-split {
  padding: 0;
  margin: 0;
  list-style: none;
}

.fin-split li {
  display: flex;
  flex-wrap: wrap;
  gap: 0 0.75rem;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
  font-size: 0.8125rem;
}

.fin-split li + li {
  border-top: 1px solid var(--f-line);
}

.fin-split li > span {
  white-space: nowrap;
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
}

.fin-split li > span:last-child {
  margin-inline-start: auto;
}

.fin-split .is-paid {
  color: var(--f-sage);
}

.fin-split s {
  color: var(--f-ink-3);
}
</style>

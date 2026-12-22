<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { formatBRL } from 'dashboard/helper/rottaPayments';

// The move as three stretches (20/40/40): each fills as its money comes in.
const props = defineProps({
  view: { type: Object, required: true },
  labels: { type: Boolean, default: true },
  amounts: { type: Boolean, default: false },
});

const share = stage =>
  stage.due ? Math.min(stage.received / stage.due, 1) * 100 : 100;
const icon = stage => {
  if (stage.paid) return 'i-lucide-check';
  if (stage.status === 'review') return 'i-lucide-eye';
  return stage.icon;
};
const summary = computed(
  () =>
    `Recebido ${formatBRL(props.view.received)} de ${formatBRL(props.view.total)}`
);
</script>

<template>
  <div class="fin-meter" role="img" :aria-label="summary">
    <div
      v-for="stage in view.stages"
      :key="stage.key"
      class="fin-meter__part"
      :class="`is-${stage.status}`"
      :style="{ flexGrow: Math.max(stage.percent, 1) }"
      :title="`${stage.long}: ${formatBRL(stage.received)} de ${formatBRL(stage.due)}`"
    >
      <span class="fin-meter__track">
        <span
          class="fin-meter__fill"
          :style="{ transform: `scaleX(${share(stage) / 100})` }"
        />
      </span>
      <span v-if="labels" class="fin-meter__label">
        <span class="fin-meter__icon" :class="icon(stage)" />
        <span class="truncate">{{ stage.name }}</span>
        <span v-if="amounts" class="fin-meter__amount">
          {{ formatBRL(stage.due) }}
        </span>
      </span>
    </div>
  </div>
</template>

<style src="./tokens.css"></style>

<style scoped>
.fin-meter {
  display: flex;
  gap: 3px;
}

.fin-meter__part {
  flex-basis: 0;
  min-width: 0;
}

.fin-meter__track {
  position: relative;
  display: block;
  height: 0.5rem;
  overflow: hidden;
  background: var(--f-sage-soft);
  border-radius: 3px;
}

.fin-meter__part:first-child .fin-meter__track {
  border-start-start-radius: 999px;
  border-end-start-radius: 999px;
}

.fin-meter__part:last-child .fin-meter__track {
  border-start-end-radius: 999px;
  border-end-end-radius: 999px;
}

.fin-meter__part.is-review .fin-meter__track {
  background: var(--f-amber-soft);
  box-shadow: inset 0 0 0 1px var(--f-amber);
}

.fin-meter__fill {
  position: absolute;
  inset: 0;
  background: var(--f-sage-fill);
  transform-origin: left center;
  transition: transform 600ms var(--f-ease);
}

.fin-meter__label {
  display: flex;
  align-items: center;
  gap: 0.25rem;
  min-width: 0;
  margin-top: 0.35rem;
  font-size: 0.6875rem;
  font-weight: 500;
  color: var(--f-ink-2);
}

.fin-meter__icon {
  flex: 0 0 auto;
  width: 0.75rem;
  height: 0.75rem;
}

.fin-meter__part.is-paid .fin-meter__label {
  color: var(--f-sage);
}

.fin-meter__part.is-review .fin-meter__label {
  color: var(--f-amber);
}

.fin-meter__amount {
  overflow: hidden;
  color: var(--f-ink-3);
  text-overflow: ellipsis;
  white-space: nowrap;
}

/* The deposit's stretch is a fifth of the bar: no room for its amount. */
@container (max-width: 34rem) {
  .fin-meter__amount {
    display: none;
  }
}
</style>

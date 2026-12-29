<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import { roadOf } from 'dashboard/helper/rottaLinkedMoves';

// What the chat is doing to join two conversations, one step at a time, as the
// server tells it. Once everything ended well it folds into one line.
const props = defineProps({
  steps: { type: Array, required: true },
  brief: { type: Object, default: null },
  busy: { type: Boolean, default: false },
});
defineEmits(['retry']);

const ICONS = {
  done: 'i-lucide-check',
  failed: 'i-lucide-x',
  skipped: 'i-lucide-minus',
};
const road = computed(() => roadOf(props.steps));
const isOpen = ref(null);
const showsSteps = computed(() => isOpen.value ?? !road.value.isSettled);
</script>

<template>
  <div class="road" :class="{ 'is-running': road.isRunning }">
    <button
      type="button"
      class="road__head"
      :aria-expanded="showsSteps"
      @click="isOpen = !showsSteps"
    >
      <span role="status">{{ road.title }}</span>
      <small>{{ road.ended }} de {{ road.items.length }}</small>
      <i class="i-lucide-chevron-down" aria-hidden="true" />
    </button>
    <div class="road__bar" aria-hidden="true">
      <i :style="{ transform: `scaleX(${road.ended / road.items.length})` }" />
    </div>
    <ol v-if="showsSteps">
      <li
        v-for="item in road.items"
        :key="item.key"
        :class="`is-${item.state}`"
      >
        <span class="road__mark" aria-hidden="true">
          <i v-if="ICONS[item.state]" :class="ICONS[item.state]" />
        </span>
        <p>
          <strong>{{ item.name }}</strong>
          <small>{{ item.text }}</small>
        </p>
      </li>
    </ol>
    <button
      v-if="road.hasFailed && !road.isRunning"
      type="button"
      class="fin-btn"
      :disabled="busy"
      @click="$emit('retry')"
    >
      <span class="i-lucide-rotate-cw size-3.5" aria-hidden="true" />
      Tentar de novo
    </button>
    <section v-if="brief" class="road__brief" aria-label="Resumo das conversas">
      <h4>Resumo das duas conversas</h4>
      <p>{{ brief.text }}</p>
      <template v-if="brief.missing?.length">
        <h4>Ainda falta</h4>
        <ul>
          <li v-for="item in brief.missing" :key="item">{{ item }}</li>
        </ul>
      </template>
    </section>
  </div>
</template>

<style scoped>
.road {
  display: grid;
  gap: 0.625rem;
  min-width: 0;
}

.road__head {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  width: 100%;
  min-height: 1.75rem;
  padding: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
  text-align: start;
}

.road__head span {
  flex: 1;
  min-width: 0;
}

.road__head small {
  font-size: 0.75rem;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  color: var(--f-ink-2);
}

.road__head i {
  width: 0.875rem;
  height: 0.875rem;
  color: var(--f-ink-2);
  transition: transform 180ms cubic-bezier(0.23, 1, 0.32, 1);
}

.road__head[aria-expanded='true'] i {
  transform: rotate(180deg);
}

.road__bar {
  height: 0.25rem;
  overflow: hidden;
  background: var(--f-line);
  border-radius: 1rem;
}

.road__bar i {
  display: block;
  height: 100%;
  background: var(--f-accent);
  border-radius: inherit;
  transform-origin: left;
  transition: transform 320ms cubic-bezier(0.23, 1, 0.32, 1);
}

.road ol {
  display: grid;
  margin: 0;
  padding: 0;
  list-style: none;
}

.road ol li {
  position: relative;
  display: grid;
  grid-template-columns: 1.25rem 1fr;
  gap: 0.625rem;
  padding-bottom: 0.75rem;
}

.road ol li:last-child {
  padding-bottom: 0;
}

/* The line that joins a step to the next one. */
.road ol li:not(:last-child)::before {
  position: absolute;
  top: 1.375rem;
  bottom: 0.125rem;
  left: 0.59375rem;
  width: 1px;
  content: '';
  background: var(--f-line);
}

.road__mark {
  display: grid;
  place-items: center;
  width: 1.25rem;
  height: 1.25rem;
  color: var(--f-ink-2);
  border-radius: 50%;
  box-shadow: inset 0 0 0 1.5px var(--f-line);
}

.road__mark i {
  width: 0.75rem;
  height: 0.75rem;
}

.is-done .road__mark {
  color: var(--f-sage);
  background: var(--f-sage-soft);
  box-shadow: none;
}

.is-failed .road__mark {
  color: var(--f-brick);
  background: var(--f-brick-soft);
  box-shadow: none;
}

.is-doing .road__mark {
  border: 2px solid var(--f-line);
  border-top-color: var(--f-accent);
  box-shadow: none;
  animation: road-turn 700ms linear infinite;
}

.road li p {
  display: grid;
  gap: 0.125rem;
  min-width: 0;
  margin: 0;
}

.road li strong {
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.25rem;
  color: var(--f-ink);
}

.is-waiting strong {
  color: var(--f-ink-2);
}

.road li small {
  font-size: 0.75rem;
  line-height: 1.1rem;
  color: var(--f-ink-2);
  overflow-wrap: anywhere;
}

.road__brief {
  display: grid;
  gap: 0.375rem;
  padding: 0.75rem;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.road__brief h4 {
  margin: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.road__brief p,
.road__brief ul {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.25rem;
  color: var(--f-ink);
  overflow-wrap: anywhere;
}

.road__brief ul {
  padding-inline-start: 1.125rem;
  list-style: disc;
}

@keyframes road-turn {
  to {
    transform: rotate(360deg);
  }
}

@media (prefers-reduced-motion: reduce) {
  .is-doing .road__mark {
    animation-duration: 2.4s;
  }

  .road__bar i,
  .road__head i {
    transition: none;
  }
}
</style>

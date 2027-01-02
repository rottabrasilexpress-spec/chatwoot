<script setup>
import { computed, onMounted, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// The stops of a move: the truck goes to the one that was pressed.
const props = defineProps({ stops: { type: Array, required: true } });
const emit = defineEmits(['ready']);
const at = ref(0);
const seen = ref(new Set([0]));
const stop = computed(() => props.stops[at.value]);
const left = computed(() => props.stops.length - seen.value.size);
const go = index => {
  at.value = index;
  seen.value = new Set([...seen.value, index]);
  if (seen.value.size === props.stops.length) emit('ready');
};
onMounted(() => props.stops.length === 1 && emit('ready'));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="tr" :style="{ '--at': at, '--of': stops.length }">
    <div class="tr__road" role="group" aria-label="Paradas da mudança">
      <span class="tr__truck" aria-hidden="true">
        <Icon icon="i-lucide-truck" />
      </span>
      <button
        v-for="(one, index) in stops"
        :key="one.name"
        type="button"
        :aria-pressed="index === at"
        :class="{ 'is-past': index <= at, 'is-seen': seen.has(index) }"
        @click="go(index)"
      >
        <i aria-hidden="true" />
        {{ one.name }}
      </button>
    </div>
    <div :key="at" class="tr__stop" role="status">
      <h3>{{ stop.title }}</h3>
      <p>{{ stop.text }}</p>
      <p class="tr__you"><b>A sua parte</b> {{ stop.you }}</p>
    </div>
    <div class="tr__next">
      <small>
        {{
          left
            ? left === 1
              ? 'Falta 1 parada'
              : `Faltam ${left} paradas`
            : 'Você viu todas'
        }}
      </small>
      <button
        v-if="at < stops.length - 1"
        type="button"
        class="fin-btn"
        @click="go(at + 1)"
      >
        Próxima parada
      </button>
    </div>
  </div>
</template>

<style scoped>
.tr__road {
  position: relative;
  display: grid;
  grid-template-columns: repeat(var(--of), minmax(0, 1fr));
  padding-top: 2.75rem;
}

.tr__road::before,
.tr__road::after {
  position: absolute;
  top: 3.25rem;
  inset-inline-start: calc(50% / var(--of));
  width: calc(100% - 100% / var(--of));
  height: 0.25rem;
  content: '';
  background: var(--f-line);
  border-radius: 999px;
}

.tr__road::after {
  background: var(--f-accent);
  transform: scaleX(calc(var(--at) / (var(--of) - 1)));
  transform-origin: left;
  transition: transform 620ms var(--f-ease);
}

.tr__truck {
  position: absolute;
  top: 0;
  inset-inline-start: calc(50% / var(--of));
  display: grid;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  margin-inline-start: -1.125rem;
  font-size: 1.125rem;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border-radius: 0.75rem;
}

/* The track is as wide as the road, so the truck moves by whole stops. */
.tr__road .tr__truck {
  left: calc((var(--at) + 0.5) * 100% / var(--of));
  transition: left 620ms var(--f-ease);
}

.tr__road button {
  position: relative;
  z-index: 1;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  align-items: center;
  min-height: 3.5rem;
  padding: 0.25rem 0.125rem;
  font-size: 0.9375rem;
  font-weight: 550;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
}

.tr__road i {
  width: 1rem;
  height: 1rem;
  margin-top: 0.125rem;
  background: var(--f-card);
  border-radius: 999px;
  box-shadow: inset 0 0 0 3px var(--f-ink-3);
  transition: box-shadow 200ms ease;
}

.tr__road .is-past i {
  box-shadow: inset 0 0 0 5px var(--f-accent);
}

.tr__road .is-seen {
  color: var(--f-ink);
}

.tr__road [aria-pressed='true'] {
  font-weight: 700;
}

.tr__stop {
  min-height: 12rem;
  padding: 1.5rem;
  margin-top: 1rem;
  background: var(--f-card);
  border-radius: 1.25rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
  animation: tr-in 320ms var(--f-ease);
}

.tr__stop h3 {
  margin: 0 0 0.5rem;
  font-size: 1.25rem;
  font-weight: 650;
  color: var(--f-ink);
}

.tr__stop p {
  margin: 0;
  font-size: 1rem;
  line-height: 1.55;
}

.tr__stop .tr__you {
  padding: 0.875rem 1rem;
  margin-top: 1rem;
  color: var(--f-ink);
  background: var(--f-accent-soft);
  border-radius: 0.875rem;
}

.tr__you b {
  display: block;
  color: var(--f-accent);
}

.tr__next {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 2.75rem;
  margin-top: 0.75rem;
}

.tr__next small {
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.tr__next .fin-btn {
  min-height: 2.5rem;
  padding: 0 1rem;
}

@keyframes tr-in {
  from {
    opacity: 0;
    transform: translateY(0.5rem);
  }
}

@media (max-width: 620px) {
  .tr__road button {
    font-size: 0.6875rem;
  }

  .tr__stop {
    padding: 1.125rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .tr__stop {
    animation: none;
  }

  .tr__road::after,
  .tr__road .tr__truck {
    transition: none;
  }
}
</style>

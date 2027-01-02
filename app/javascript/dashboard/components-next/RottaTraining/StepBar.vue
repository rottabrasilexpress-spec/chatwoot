<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// What is happening in the scene, and the controls to go at your own pace.
const props = defineProps({
  steps: { type: Array, required: true },
  player: { type: Object, required: true },
});
const index = computed(() => props.player.index.value);
const playing = computed(() => props.player.playing.value);
const isLast = computed(() => props.player.isLast.value);
const playName = computed(() => {
  if (playing.value) return 'Pausar';
  return isLast.value ? 'Ver de novo' : 'Continuar sozinho';
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="sbar">
    <p :key="index" aria-live="polite">{{ steps[index].say }}</p>
    <div>
      <button
        type="button"
        class="sbar__play"
        :aria-label="playName"
        :title="playName"
        @click="player.toggle()"
      >
        <Icon
          :icon="
            playing
              ? 'i-lucide-pause'
              : isLast
                ? 'i-lucide-rotate-ccw'
                : 'i-lucide-play'
          "
        />
      </button>
      <span class="sbar__dots" aria-hidden="true">
        <i
          v-for="(step, at) in steps"
          :key="step.say"
          :class="{ 'is-on': at <= index }"
        />
      </span>
      <small>{{ index + 1 }} de {{ steps.length }}</small>
      <button
        type="button"
        class="fin-btn"
        :disabled="!index"
        @click="player.go(index - 1)"
      >
        Anterior
      </button>
      <button
        type="button"
        class="fin-btn"
        :disabled="isLast"
        @click="player.go(index + 1)"
      >
        Seguinte
      </button>
    </div>
  </div>
</template>

<style scoped>
.sbar {
  padding: 0.875rem 0 0;
}

.sbar p {
  min-height: 3em;
  margin: 0 0 0.75rem;
  font-size: 1.0625rem;
  line-height: 1.5;
  color: var(--f-ink);
  text-wrap: pretty;
  animation: sbar-in 260ms var(--f-ease);
}

.sbar > div {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}

.sbar__play {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border: 0;
  border-radius: 999px;
}

.sbar__dots {
  display: flex;
  flex: 1;
  gap: 0.25rem;
  min-width: 0;
}

.sbar__dots i {
  flex: 1;
  max-width: 2rem;
  height: 0.25rem;
  background: var(--f-line);
  border-radius: 999px;
  transition: background-color 200ms ease;
}

.sbar__dots .is-on {
  background: var(--f-accent);
}

.sbar small {
  font-size: 0.8125rem;
  color: var(--f-ink-2);
  white-space: nowrap;
}

.sbar .fin-btn {
  min-height: 2.5rem;
}

@keyframes sbar-in {
  from {
    opacity: 0;
    transform: translateY(0.375rem);
  }
}

@media (max-width: 560px) {
  .sbar {
    padding-top: 0.625rem;
  }

  .sbar p {
    margin-bottom: 0.5rem;
    font-size: 1rem;
  }

  .sbar small {
    display: none;
  }
}

@media (prefers-reduced-motion: reduce) {
  .sbar p {
    animation: none;
  }
}
</style>

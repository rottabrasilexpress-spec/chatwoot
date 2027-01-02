<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import StepBar from './StepBar.vue';
import { isCalm, useStepPlayer } from './useStepPlayer';

// A conversation of the chat with an invented client. It plays by itself, with a
// circle on what is being explained and a pointer that presses; or, with
// `asks`, the person has to find each thing on it.
const props = defineProps({
  name: { type: String, required: true },
  label: { type: String, required: true },
  parts: { type: Array, required: true },
  steps: { type: Array, default: () => [] },
  asks: { type: Array, default: null },
});
const emit = defineEmits(['ready', 'miss']);

const HOLD = '\u00a0';
const isHunt = !!props.asks;
const player = isHunt ? null : useStepPlayer(props.steps, () => emit('ready'));
const index = computed(() => player?.index.value ?? 0);

// The screen at this step is what every step until it did, so going back works.
const view = computed(() => {
  const state = { label: props.label, ai: true, shown: new Set() };
  props.parts.forEach(({ id, off }) => !off && state.shown.add(id));
  props.steps.slice(0, index.value + 1).forEach(step => {
    step.show?.forEach(id => state.shown.add(id));
    step.hide?.forEach(id => state.shown.delete(id));
    if (step.label) state.label = step.label;
    if ('ai' in step) state.ai = step.ai;
  });
  return state;
});

// ---------- hunt ----------
const asked = ref(0);
const told = ref(null);
const ask = computed(() => props.asks?.[asked.value]);
const find = id => {
  if (!isHunt || told.value?.right) return;
  const right = id === ask.value.at;
  told.value = { right, text: right ? ask.value.right : ask.value.hint, id };
  if (!right) emit('miss');
  else if (asked.value === props.asks.length - 1) emit('ready');
};
const nextAsk = () => {
  asked.value += 1;
  told.value = null;
};

// ---------- circle, pointer and typing ----------
const screen = ref(null);
const spot = ref(null);
const pointer = ref(null);
const typed = ref('');
const target = computed(() => {
  if (!isHunt) return props.steps[index.value].at;
  return told.value?.right ? told.value.id : '';
});
let clocks = [];
const later = (run, ms) => clocks.push(setTimeout(run, ms));
const clear = () => {
  clocks.forEach(clearTimeout);
  clocks = [];
};
const place = () => {
  const element = screen.value?.querySelector(`[data-part="${target.value}"]`);
  if (!element) {
    spot.value = null;
    return;
  }
  const own = screen.value.getBoundingClientRect();
  const at = element.getBoundingClientRect();
  spot.value = {
    left: at.left - own.left - 5,
    top: at.top - own.top - 5,
    width: at.width + 10,
    height: at.height + 10,
  };
};
const play = async () => {
  clear();
  typed.value = '';
  pointer.value = null;
  await nextTick();
  place();
  // Messages move while they come in.
  later(place, 320);
  const step = props.steps[index.value];
  if (!step || isHunt) return;
  if (step.type) {
    if (isCalm()) typed.value = step.type;
    else
      [...step.type].forEach((_, at) =>
        later(
          () => {
            typed.value = step.type.slice(0, at + 1);
          },
          500 + at * 34
        )
      );
  }
  if (step.tap && !isCalm())
    later(() => {
      const { left, top, width, height } = spot.value || {};
      pointer.value = { left: left + width + 40, top: top + height + 50 };
      later(() => {
        pointer.value = { left: left + width / 2, top: top + height / 2 };
      }, 60);
      later(() => {
        pointer.value = { ...pointer.value, pressed: true };
      }, 760);
      later(() => {
        pointer.value = null;
      }, 1300);
    }, 250);
};
watch([index, told], play);
let watcher;
onMounted(() => {
  play();
  watcher = new ResizeObserver(place);
  watcher.observe(screen.value);
});
onBeforeUnmount(() => {
  clear();
  watcher?.disconnect();
});
const tag = computed(() => (isHunt ? 'button' : 'span'));
const press = id => (isHunt ? { type: 'button', onClick: () => find(id) } : {});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="cs">
    <div v-if="isHunt" class="cs__ask" aria-live="polite">
      <b>{{ ask.ask }}</b>
      <small>{{ asked + 1 }} de {{ asks.length }}</small>
    </div>
    <div
      ref="screen"
      class="cs__screen"
      :class="{ 'is-hunt': isHunt }"
      :role="isHunt ? 'group' : 'img'"
      :aria-label="`Conversa de ${name}`"
    >
      <header>
        <span class="cs__face" aria-hidden="true">{{ name[0] }}</span>
        <div class="cs__who">
          <b>{{ name }}</b>
          <component
            :is="tag"
            v-bind="press('label')"
            :key="view.label"
            class="cs__label"
            data-part="label"
          >
            {{ view.label }}
          </component>
        </div>
        <component
          :is="tag"
          v-bind="press('ai')"
          class="cs__ai"
          :class="{ 'is-on': view.ai }"
          data-part="ai"
          :aria-label="view.ai ? 'IA ligada' : 'IA desligada'"
        >
          <Icon icon="i-lucide-bot" /><i />
        </component>
        <component
          :is="tag"
          v-bind="press('contract')"
          class="cs__button"
          data-part="contract"
          aria-label="Fazer contrato"
        >
          <Icon icon="i-lucide-file-pen-line" />
          <em>Fazer contrato</em>
        </component>
        <component
          :is="tag"
          v-bind="press('profile')"
          class="cs__button"
          data-part="profile"
          aria-label="Perfil"
        >
          <Icon icon="i-lucide-circle-user-round" />
          <em>Perfil</em>
        </component>
      </header>
      <div class="cs__talk">
        <TransitionGroup name="cs-in">
          <component
            :is="tag"
            v-for="part in parts.filter(({ id }) => view.shown.has(id))"
            v-bind="press(part.id)"
            :key="part.id"
            :data-part="part.id"
            class="cs__part"
            :class="[`is-${part.type}`, part.tone && `is-${part.tone}`]"
          >
            <Icon v-if="part.type === 'audio'" icon="i-lucide-mic" />
            <Icon v-if="part.icon" :icon="part.icon" />
            <span>
              <small v-if="part.who">{{ part.who }}</small>
              {{ part.text }}
              <small v-if="part.sub">{{ part.sub }}</small>
            </span>
            <i v-if="part.type === 'audio'" class="cs__wave" />
          </component>
        </TransitionGroup>
      </div>
      <component
        :is="tag"
        v-bind="press('field')"
        class="cs__field"
        data-part="field"
      >
        <Icon icon="i-lucide-paperclip" />
        <span :class="{ 'is-typed': typed }">
          {{ typed || (isHunt ? 'Digite uma mensagem' : HOLD) }}
        </span>
        <Icon icon="i-lucide-mic" />
      </component>
      <span
        v-if="spot"
        :key="`${index}-${target}`"
        class="cs__ring"
        :style="{
          left: `${spot.left}px`,
          top: `${spot.top}px`,
          width: `${spot.width}px`,
          height: `${spot.height}px`,
        }"
        aria-hidden="true"
      />
      <span
        v-if="pointer"
        class="cs__hand"
        :class="{ 'is-pressed': pointer.pressed }"
        :style="{
          transform: `translate(${pointer.left}px, ${pointer.top}px)`,
        }"
        aria-hidden="true"
      >
        <Icon icon="i-lucide-mouse-pointer-2" />
      </span>
    </div>
    <StepBar v-if="player" :steps="steps" :player="player" />
    <div
      v-else
      class="cs__told"
      :class="told && (told.right ? 'is-right' : 'is-wrong')"
      role="status"
    >
      <template v-if="told">
        <Icon
          :icon="told.right ? 'i-lucide-circle-check' : 'i-lucide-lightbulb'"
        />
        <p>{{ told.text }}</p>
        <button
          v-if="told.right && asked < asks.length - 1"
          type="button"
          class="fin-btn is-main"
          @click="nextAsk"
        >
          Próxima
        </button>
      </template>
      <p v-else>Toque na tela acima.</p>
    </div>
  </div>
</template>

<style scoped>
.cs__screen {
  position: relative;
  display: flex;
  flex-direction: column;
  overflow: hidden;
  font-size: 0.9375rem;
  line-height: 1.4;
  color: var(--f-ink);
  user-select: none;
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 18px 48px rgb(40 26 14 / 0.14);
}

.cs__screen button {
  font: inherit;
  color: inherit;
  text-align: start;
  background: transparent;
  border: 0;
}

.cs__screen header {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.75rem 0.875rem;
  border-bottom: 0.5px solid var(--f-line);
}

.cs__face {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  font-weight: 650;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.cs__who {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 0.3125rem;
  align-items: flex-start;
  min-width: 0;
}

.cs__who b {
  overflow: hidden;
  max-width: 100%;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cs__screen .cs__label {
  padding: 0.0625rem 0.5rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-sage);
  white-space: nowrap;
  background: var(--f-sage-soft);
  border-radius: 999px;
  animation: cs-pop 320ms var(--f-ease);
}

.cs__screen .cs__button {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.375rem;
  align-items: center;
  height: 2.25rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: var(--f-field);
  border-radius: 999px;
}

.cs__button > em {
  font-style: normal;
}

.cs__screen .cs__ai {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.375rem;
  align-items: center;
  height: 2.25rem;
  padding: 0 0.625rem;
  color: var(--f-ink-2);
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.cs__ai > i {
  position: relative;
  width: 1.75rem;
  height: 1.0625rem;
  background: color-mix(in srgb, var(--f-ink), transparent 74%);
  border-radius: 999px;
  transition: background-color 220ms ease;
}

.cs__ai > i::after {
  position: absolute;
  inset-block-start: 0.125rem;
  inset-inline-start: 0.125rem;
  width: 0.8125rem;
  height: 0.8125rem;
  content: '';
  background: #fff;
  border-radius: 999px;
  transition: transform 220ms var(--f-ease);
}

.cs__ai.is-on {
  color: var(--f-sage);
}

.cs__ai.is-on > i {
  background: var(--f-sage-fill);
}

.cs__ai.is-on > i::after {
  transform: translateX(0.6875rem);
}

.cs__talk {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  justify-content: flex-end;
  height: clamp(10.5rem, 32vh, 17rem);
  padding: 1rem;
  /* A full conversation goes up and out, never over the name. */
  overflow: hidden;
  background: var(--f-paper);
}

.cs__screen .cs__part {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  flex-shrink: 0;
  align-self: flex-start;
  max-width: 82%;
  padding: 0.5rem 0.75rem;
  background: var(--f-card);
  border-radius: 1rem 1rem 1rem 0.25rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cs__screen .cs__part.is-us {
  align-self: flex-end;
  background: color-mix(in srgb, var(--f-accent) 16%, var(--f-card));
  border-radius: 1rem 1rem 0.25rem;
  box-shadow: none;
}

.cs__part small {
  display: block;
  font-size: 0.75rem;
  font-weight: 550;
  color: var(--f-ink-2);
}

.cs__screen .cs__part.is-note {
  align-self: stretch;
  max-width: none;
  padding: 0.625rem 0.875rem;
  font-weight: 600;
  background: var(--f-accent-soft);
  border-radius: 0.875rem;
  box-shadow: none;
}

.cs__screen .cs__part.is-note.is-amber {
  background: var(--f-amber-soft);
}

.cs__screen .cs__part.is-note.is-sage {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.cs__wave {
  width: 5rem;
  height: 1rem;
  background: repeating-linear-gradient(
    90deg,
    var(--f-ink-3) 0 2px,
    transparent 2px 5px
  );
  mask: radial-gradient(ellipse at center, #000 40%, transparent 75%);
}

.cs__screen .cs__field {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 3rem;
  padding: 0.5rem 0.875rem;
  margin: 0.625rem 0.875rem;
  color: var(--f-ink-3);
  background: var(--f-field);
  border-radius: 1.5rem;
}

.cs__field > span:nth-child(2) {
  flex: 1;
  min-width: 0;
}

.cs__field .is-typed {
  color: var(--f-ink);
}

.cs__field .is-typed::after {
  display: inline-block;
  width: 1.5px;
  height: 1em;
  margin-inline-start: 1px;
  vertical-align: -0.15em;
  content: '';
  background: var(--f-accent);
}

.cs__ring {
  position: absolute;
  z-index: 2;
  pointer-events: none;
  border: 2.5px solid var(--f-accent);
  border-radius: 1.125rem;
  box-shadow: 0 0 0 5px var(--f-accent-soft);
  animation: cs-ring 380ms var(--f-ease);
  transition:
    left 200ms var(--f-ease),
    top 200ms var(--f-ease),
    width 200ms var(--f-ease),
    height 200ms var(--f-ease);
}

.cs__hand {
  position: absolute;
  top: 0;
  left: 0;
  z-index: 3;
  font-size: 1.625rem;
  color: var(--f-ink);
  pointer-events: none;
  filter: drop-shadow(0 2px 5px rgb(0 0 0 / 0.35));
  transition: transform 620ms var(--f-ease);
}

.cs__hand > * {
  transition: transform 140ms ease;
}

.cs__hand.is-pressed > * {
  transform: scale(0.78);
}

.cs__ask {
  display: flex;
  gap: 1rem;
  align-items: baseline;
  justify-content: space-between;
  margin-bottom: 0.875rem;
  font-size: 1.0625rem;
  color: var(--f-ink);
}

.cs__ask small {
  flex-shrink: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.is-hunt [data-part] {
  cursor: pointer;
}

.cs__screen button:focus-visible {
  outline: 2px solid var(--f-accent);
  outline-offset: 3px;
}

.cs__told {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 3.5rem;
  padding: 0.625rem 0.875rem;
  margin-top: 0.875rem;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 0.875rem;
}

.cs__told p {
  flex: 1;
  margin: 0;
}

.cs__told.is-right {
  background: var(--f-sage-soft);
}

.cs__told.is-wrong {
  background: var(--f-amber-soft);
}

.cs-in-enter-active {
  transition:
    opacity 260ms ease,
    transform 320ms var(--f-ease);
}

.cs-in-enter-from {
  opacity: 0;
  transform: translateY(0.75rem) scale(0.97);
}

@keyframes cs-ring {
  from {
    opacity: 0;
    transform: scale(1.14);
  }
}

@keyframes cs-pop {
  from {
    opacity: 0;
    transform: scale(0.86);
  }
}

@media (max-width: 620px) {
  .cs__button > em {
    display: none;
  }

  .cs__talk {
    height: clamp(9.5rem, 25vh, 15rem);
    padding: 0.75rem;
  }

  .cs__screen .cs__button {
    justify-content: center;
    width: 2.25rem;
    padding: 0;
  }

  .cs__screen header {
    padding: 0.625rem;
  }

  .cs__screen .cs__part {
    max-width: 90%;
  }
}

@media (prefers-reduced-motion: reduce) {
  .cs__ring,
  .cs__label,
  .cs-in-enter-active {
    transition: none;
    animation: none !important;
  }
}
</style>

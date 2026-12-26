<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useRoute, useRouter } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  isDeveloper,
  LAST_RELEASE,
  NEWS_KEY,
  pendingReleases,
  remember,
  savedStep,
  saveStep,
  STEP_KEY,
} from './newsConfig';
import NewsDemo from './NewsDemo.vue';
import { frameOf, placeCard, visible } from './newsTargets';
import { stepsOf } from './release';
import '../RottaPayments/tokens.css';

// The tour of an update, over any screen of the chat. It goes page by page,
// points at each thing and only leaves after the last step. Shown again from
// "Novidades" (`replay`), it can be closed at any time.
const props = defineProps({ replay: { type: String, default: '' } });
const emit = defineEmits(['done']);
const START_MS = 1200;
const FIND_MS = 200;
// Then the step goes on without pointing at anything.
const GIVE_UP_MS = 3000;
// Long enough to read, so nobody just clicks through.
const READ_MS = { least: 1500, letter: 9, most: 3500 };
const ARROWS = {
  left: 'i-lucide-arrow-left',
  right: 'i-lucide-arrow-right',
  up: 'i-lucide-arrow-up',
  down: 'i-lucide-arrow-down',
};

const route = useRoute();
const router = useRouter();
const { uiSettings, updateUISettings } = useUISettings();
const currentUser = useMapGetter('getCurrentUser');
const canLeave = computed(
  () => Boolean(props.replay) || isDeveloper(currentUser.value)
);

// Chosen once: finishing must not change what is on the screen.
const releases = props.replay
  ? [props.replay]
  : pendingReleases(uiSettings.value);
const steps = stepsOf(releases);
const total = steps.length;
const index = ref(props.replay ? 0 : savedStep(releases[0], total));
const step = computed(() => steps[index.value]);
const isLast = computed(() => index.value === total - 1);
const shown = ref(false);
const canGo = ref(false);
const lost = ref(false);
const card = ref(null);
const nextButton = ref(null);
const cardSize = ref({ width: 380, height: 240 });
const view = ref({ width: window.innerWidth, height: window.innerHeight });
const rect = ref(null);
const frame = computed(() => frameOf(rect.value, view.value));
const place = computed(() =>
  placeCard(frame.value, cardSize.value, view.value)
);
const readMs = computed(() => {
  const { body = '', after = '', list = [] } = step.value;
  const letters = [body, after, ...list.map(([, text]) => text)].join(
    ''
  ).length;
  return Math.min(READ_MS.least + letters * READ_MS.letter, READ_MS.most);
});

let target = null;
let started = 0;
let lastFind = 0;
let frameId = 0;
let readTimer;
let startTimer;
let cameFrom = null;

const samePlace = (a, b) =>
  !a ||
  !b ||
  ['top', 'left', 'right', 'bottom'].every(
    side => Math.abs(a[side] - b[side]) < 0.5
  );
// Follows the target while the page scrolls, loads and changes size.
const follow = now => {
  frameId = requestAnimationFrame(follow);
  const { innerWidth: width, innerHeight: height } = window;
  if (width !== view.value.width || height !== view.value.height)
    view.value = { width, height };
  if (step.value.target && !visible(target) && now - lastFind > FIND_MS) {
    lastFind = now;
    target = step.value.target();
    lost.value = !target && now - started > GIVE_UP_MS;
  }
  const next = visible(target)?.getBoundingClientRect() || null;
  if (Boolean(next) !== Boolean(rect.value) || !samePlace(next, rect.value))
    rect.value = next;
  if (!card.value) return;
  const { offsetWidth, offsetHeight } = card.value;
  if (
    offsetWidth !== cardSize.value.width ||
    offsetHeight !== cardSize.value.height
  )
    cardSize.value = { width: offsetWidth, height: offsetHeight };
};

const enter = async () => {
  target = null;
  lost.value = false;
  canGo.value = false;
  started = performance.now();
  const { value: current } = step;
  clearTimeout(readTimer);
  readTimer = setTimeout(
    () => {
      canGo.value = true;
    },
    canLeave.value ? 0 : readMs.value
  );
  if (current.route && route.name !== current.route.name) {
    cameFrom = cameFrom || route.fullPath;
    await router.push({
      ...current.route,
      params: { accountId: route.params.accountId },
    });
  }
  await nextTick();
  nextButton.value?.focus({ preventScroll: true });
  // The page may still be loading what this step shows.
  const prepare = tries => {
    if (current !== step.value || !current.before) return;
    current.before();
    if (tries && !current.target?.()) setTimeout(() => prepare(tries - 1), 500);
  };
  prepare(5);
};
const finish = async () => {
  shown.value = false;
  if (!props.replay) {
    remember(STEP_KEY, null);
    updateUISettings({ [NEWS_KEY]: LAST_RELEASE });
  }
  if (cameFrom && route.fullPath !== cameFrom) router.push(cameFrom);
  emit('done');
};
const next = () => {
  if (!canGo.value) return;
  if (isLast.value) finish();
  else index.value += 1;
};
const back = () => {
  if (index.value) index.value -= 1;
};
watch(index, value => {
  if (!props.replay) saveStep(releases[0], value);
  enter();
});

const onKey = event => {
  // A question of the chat on top, like the daily reminders, is answered first.
  if (!shown.value || document.querySelector('dialog:modal')) return;
  if (event.key === 'Tab') {
    const buttons = [...card.value.querySelectorAll('button')];
    const move = event.shiftKey ? -1 : 1;
    const at = buttons.indexOf(document.activeElement);
    event.preventDefault();
    buttons[(at + move + buttons.length) % buttons.length]?.focus();
  } else if (event.key === 'ArrowRight') next();
  else if (event.key === 'ArrowLeft') back();
  else if (['Enter', ' '].includes(event.key)) {
    // The focused button answers by itself.
    if (card.value.contains(document.activeElement)) return;
    event.preventDefault();
  } else if (event.key === 'Escape') {
    event.preventDefault();
    if (canLeave.value) finish();
  } else return;
  event.stopPropagation();
};

onMounted(() => {
  startTimer = setTimeout(() => {
    shown.value = true;
    frameId = requestAnimationFrame(follow);
    enter();
  }, START_MS);
  document.addEventListener('keydown', onKey, true);
});
onBeforeUnmount(() => {
  clearTimeout(startTimer);
  clearTimeout(readTimer);
  cancelAnimationFrame(frameId);
  document.removeEventListener('keydown', onKey, true);
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <Teleport to="body">
    <div
      v-if="shown"
      class="rotta-fin news"
      role="dialog"
      aria-modal="true"
      aria-labelledby="news-title"
      @click.stop
      @pointerdown.stop
    >
      <div
        v-if="frame"
        class="news__frame"
        :style="{
          transform: `translate(${frame.left}px, ${frame.top}px)`,
          width: `${frame.width}px`,
          height: `${frame.height}px`,
        }"
      />
      <div v-else class="news__veil" />
      <span
        v-if="place.arrow"
        class="news__arrow"
        :class="`to-${place.arrow.to}`"
        :style="{ left: `${place.arrow.x}px`, top: `${place.arrow.y}px` }"
        aria-hidden="true"
      >
        <Icon :icon="ARROWS[place.arrow.to]" />
      </span>

      <section
        ref="card"
        class="news__card"
        :style="{ transform: `translate(${place.left}px, ${place.top}px)` }"
      >
        <p class="news__count">
          <Icon v-if="step.icon" :icon="step.icon" />
          {{ total > 1 ? `Passo ${index + 1} de ${total}` : 'O que mudou' }}
          <button
            v-if="replay && !isLast"
            type="button"
            class="news__leave"
            @click="finish"
          >
            Fechar
          </button>
        </p>
        <div aria-live="polite">
          <h2 id="news-title">{{ step.title }}</h2>
          <p v-if="step.body">{{ step.body }}</p>
          <NewsDemo v-if="step.demo" v-bind="step.demo" />
          <ul v-if="step.list">
            <li v-for="[icon, text] in step.list" :key="text">
              <span><Icon :icon="icon" /></span>{{ text }}
            </li>
          </ul>
          <p v-if="step.after">{{ step.after }}</p>
          <p v-if="lost && step.fallback" class="news__lost">
            {{ step.fallback }}
          </p>
        </div>
        <!-- Only Kelvin: everybody else goes through the steps. -->
        <button
          v-if="canLeave && !replay"
          type="button"
          class="fin-btn news__skip"
          @click="finish"
        >
          <Icon icon="i-lucide-check-check" />
          Dispensar, não mostrar mais
        </button>
        <footer>
          <progress
            :class="{ invisible: total === 1 }"
            :value="index + 1"
            :max="total"
            aria-hidden="true"
          />
          <button
            v-if="index"
            type="button"
            class="fin-btn is-plain"
            @click="back"
          >
            Voltar
          </button>
          <button
            ref="nextButton"
            type="button"
            class="fin-btn is-main news__next"
            :class="{ 'is-reading': !canGo }"
            :aria-disabled="!canGo"
            @click="next"
          >
            <i :key="index" :style="{ animationDuration: `${readMs}ms` }" />
            <span>{{ isLast ? 'Entendi' : 'Próximo' }}</span>
          </button>
        </footer>
      </section>
    </div>
  </Teleport>
</template>

<style scoped>
.news {
  position: fixed;
  inset: 0;
  z-index: 10000;
}

/* The notices on the corner wait: they covered what the tour points at. */
:global(body:has(> .news) .rotta-corner-notices) {
  visibility: hidden;
}

.news__veil {
  position: absolute;
  inset: 0;
  background: rgb(24 16 10 / 0.46);
}

.news__frame {
  position: absolute;
  top: 0;
  left: 0;
  pointer-events: none;
  border-radius: 0.875rem;
  box-shadow:
    0 0 0 2.5px var(--rotta-accent-top, #ba6b42),
    0 0 0 200vmax rgb(24 16 10 / 0.46);
  transition:
    transform 320ms var(--f-ease),
    width 320ms var(--f-ease),
    height 320ms var(--f-ease);
}

.news__arrow {
  position: absolute;
  display: grid;
  place-items: center;
  width: 2.125rem;
  height: 2.125rem;
  margin: -1.0625rem 0 0 -1.0625rem;
  font-size: 1.25rem;
  color: #fff;
  pointer-events: none;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
  box-shadow: 0 6px 18px rgb(0 0 0 / 0.28);
  animation: news-point 900ms ease-in-out infinite alternate;
}

.news__arrow.to-left {
  --by: -6px, 0;
}

.news__arrow.to-right {
  --by: 6px, 0;
}

.news__arrow.to-up {
  --by: 0, -6px;
}

.news__arrow.to-down {
  --by: 0, 6px;
}

@keyframes news-point {
  to {
    transform: translate(var(--by));
  }
}

.news__card {
  position: absolute;
  top: 0;
  left: 0;
  width: min(23.75rem, calc(100vw - 1.5rem));
  max-height: calc(100dvh - 2rem);
  padding: 1.125rem 1.25rem 1rem;
  overflow-y: auto;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink-2);
  background: var(--f-paper);
  border-radius: 1.375rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 24px 60px rgb(30 18 10 / 0.38);
  transition: transform 320ms var(--f-ease);
}

.news__card p {
  margin: 0.375rem 0 0;
}

.news__card .news__count {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  margin: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-accent);
}

.news__count > :first-child:not(button) {
  width: 1rem;
  height: 1rem;
}

.news__leave {
  min-height: 1.75rem;
  margin: -0.375rem -0.375rem -0.375rem auto;
  padding: 0 0.625rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.news__leave:hover {
  color: var(--f-ink);
}

@media (pointer: coarse) {
  .news__leave {
    min-height: 2.5rem;
  }
}

.news__card h2 {
  margin: 0.25rem 0 0;
  font-size: 1.1875rem;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.015em;
  color: var(--f-ink);
}

.news__card ul {
  display: grid;
  gap: 0.5rem;
  padding: 0;
  margin: 0.75rem 0 0;
  list-style: none;
}

.news__card li {
  display: flex;
  gap: 0.625rem;
  align-items: flex-start;
  color: var(--f-ink);
}

.news__card li > span {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.625rem;
  height: 1.625rem;
  margin-top: -0.125rem;
  font-size: 0.9375rem;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 0.5rem;
}

.news__card .news__lost {
  padding: 0.5rem 0.75rem;
  margin-top: 0.75rem;
  font-size: 0.8125rem;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 0.75rem;
}

.news__card .news__skip {
  width: 100%;
  min-height: 2.25rem;
  margin-top: 1rem;
}

.news__card .news__skip + footer {
  margin-top: 0.75rem;
}

.news__card footer {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin-top: 1.125rem;
}

.news__card progress {
  flex: 1;
  height: 0.3125rem;
  overflow: hidden;
  appearance: none;
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.news__card progress::-webkit-progress-bar {
  background: var(--f-field);
}

.news__card progress::-webkit-progress-value {
  background: var(--rotta-accent-top, #ba6b42);
  border-radius: 999px;
}

.news__card progress::-moz-progress-bar {
  background: var(--rotta-accent-top, #ba6b42);
}

.news__next.news__next {
  position: relative;
  min-width: 6.5rem;
  min-height: 2.25rem;
  overflow: hidden;
}

.news__next span {
  position: relative;
}

/* Fills up while there is something to read. */
.news__next i {
  display: none;
}

.news__next.is-reading {
  cursor: default;
  background: color-mix(
    in srgb,
    var(--rotta-accent-bottom, #a45730),
    #3b2a20 45%
  );
}

.news__next.is-reading i {
  position: absolute;
  inset: 0;
  display: block;
  background: var(--rotta-accent-bottom, #a45730);
  transform-origin: left;
  animation: news-read linear both;
}

@keyframes news-read {
  from {
    transform: scaleX(0);
  }
}

@media (pointer: coarse) {
  .news__card .fin-btn.fin-btn {
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .news__card,
  .news__frame {
    transition: none;
  }

  .news__arrow {
    animation: none;
  }
}
</style>

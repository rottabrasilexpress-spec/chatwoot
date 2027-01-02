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
  canSkipNews,
  LAST_RELEASE,
  NEWS_KEY,
  pendingReleases,
  remember,
  savedStep,
  saveStep,
  STEP_KEY,
} from './newsConfig';
import NewsStage from './NewsStage.vue';
import {
  arrowPaths,
  frameOf,
  placeCard,
  placeStage,
  ringPath,
  veilPath,
  visible,
  WIDE,
} from './newsTargets';
import { stepsOf } from './release';
import '../RottaPayments/tokens.css';

// The tour of an update, over any screen of the chat. It opens the place where
// the change happened (a page, or a window with an invented client), blurs the
// rest, circles the thing, points an arrow at it and, when there is something to
// press, a pointer shows the click. It only leaves after the last step. Shown again from
// "Novidades" (`replay`), it can be closed at any time.
const props = defineProps({ replay: { type: String, default: '' } });
const emit = defineEmits(['done']);
const START_MS = 1200;
const FIND_MS = 200;
// Then the step goes on without pointing at anything.
const GIVE_UP_MS = 6000;
// The target has to stand still for this long before the circle is drawn.
const STILL_MS = 260;
const POINTER = { wait: 900, go: 650, press: 170, key: 75, rest: 900 };
// Long enough to read, so nobody just clicks through.
const READ_MS = { least: 1500, letter: 9, most: 3500 };
const CORNER_SCENES = ['finish', 'sign', 'sent', 'expired', 'crew'];

const route = useRoute();
const router = useRouter();
const { uiSettings, updateUISettings } = useUISettings();
const currentUser = useMapGetter('getCurrentUser');
const canLeave = computed(
  () => Boolean(props.replay) || canSkipNews(currentUser.value)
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
const bounds = ref(null);
const stage = ref(null);
const stagePlace = computed(() => {
  const { demo } = step.value;
  if (!demo) return null;
  const kind = CORNER_SCENES.includes(demo.scene) ? 'corner' : 'window';
  return { ...placeStage(kind, cardSize.value, view.value), kind };
});
const frame = computed(() => frameOf(rect.value, view.value, bounds.value));
const place = computed(() =>
  placeCard(frame.value, cardSize.value, view.value, stagePlace.value)
);
const veil = computed(
  () => `path(evenodd, "${veilPath(frame.value, view.value)}")`
);
// The circle and the arrow are drawn once the target stops moving.
const still = ref(false);
const ring = computed(() => frame.value && ringPath(frame.value));
const arrow = computed(
  () => place.value.arrow && arrowPaths(place.value.arrow)
);
const pointer = ref(null);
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
let movedAt = 0;
let reveal = false;
let run = 0;

const samePlace = (a, b) =>
  !a ||
  !b ||
  ['top', 'left', 'right', 'bottom'].every(
    side => Math.abs(a[side] - b[side]) < 0.5
  );
const findTarget = () => {
  const { demo, target: find } = step.value;
  if (!demo) return find?.() || null;
  return visible(stage.value?.$el?.querySelector(demo.focus));
};
// Brings the target to the middle of the example, or its top when it is tall.
const showInStage = () => {
  const { body } = stage.value || {};
  const element = stage.value?.$el?.querySelector(step.value.demo?.focus);
  if (!body || !element) return;
  const tall = element.offsetHeight > body.clientHeight * 0.8;
  element.scrollIntoView({
    block: tall ? 'start' : 'center',
    behavior: 'smooth',
  });
};

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });
const calm = () =>
  window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
const write = (element, value) => {
  element.value = value;
  element.dispatchEvent(new Event('input', { bubbles: true }));
};
// A pointer leaves the card, presses the real button of the example and the
// screen answers. `unless`: it was already done, when the person comes back.
const showHow = async mine => {
  const { act, demo } = step.value;
  const root = stage.value?.$el;
  if (!act || !demo || !root || (act.unless && root.querySelector(act.unless)))
    return;
  const element = root.querySelector(act.press);
  if (!element) return;
  if (!calm()) {
    await wait(POINTER.wait);
    if (mine !== run) return;
    const start = place.value.arrow?.tail || {
      x: place.value.left,
      y: place.value.top,
    };
    pointer.value = { ...start, pressed: false };
    await wait(40);
    if (mine !== run) return;
    const at = element.getBoundingClientRect();
    pointer.value = {
      x: at.left + Math.min(at.width / 2, 90),
      y: at.top + at.height / 2,
      pressed: false,
    };
    await wait(POINTER.go);
    if (mine !== run) return;
    pointer.value = { ...pointer.value, pressed: true };
    await wait(POINTER.press);
    if (mine !== run) return;
    pointer.value = { ...pointer.value, pressed: false };
  }
  if (act.write) {
    const letters = calm()
      ? [act.write]
      : [...act.write].map((_, at) => act.write.slice(0, at + 1));
    for (let at = 0; at < letters.length && mine === run; at += 1) {
      write(element, letters[at]);
      // eslint-disable-next-line no-await-in-loop
      if (!calm()) await wait(POINTER.key);
    }
    // The person went on in the middle: the next steps show the whole value.
    if (mine !== run && element.isConnected) write(element, act.write);
  } else element.click();
  await wait(POINTER.rest);
  if (mine === run) pointer.value = null;
};

// Follows the target while the page scrolls, loads and changes size.
const follow = now => {
  frameId = requestAnimationFrame(follow);
  const { innerWidth: width, innerHeight: height } = window;
  if (width !== view.value.width || height !== view.value.height) {
    view.value = { width, height };
    reveal = true;
  }
  const { demo, target: pointsAt } = step.value;
  if (
    (demo || pointsAt) &&
    (!target?.isConnected || !visible(target)) &&
    now - lastFind > FIND_MS
  ) {
    lastFind = now;
    target = findTarget();
    lost.value = !target && now - started > GIVE_UP_MS;
    // It may have just shown up below what is on screen.
    if (demo) reveal = true;
  }
  if (reveal && demo && stage.value) {
    reveal = false;
    showInStage();
  }
  const inside =
    stagePlace.value?.kind === 'window'
      ? stage.value?.body?.getBoundingClientRect()
      : null;
  if (
    Boolean(inside) !== Boolean(bounds.value) ||
    !samePlace(inside, bounds.value)
  )
    bounds.value = inside || null;
  const next = visible(target)?.getBoundingClientRect() || null;
  if (Boolean(next) !== Boolean(rect.value) || !samePlace(next, rect.value)) {
    rect.value = next;
    movedAt = now;
  }
  if (!still.value && next && now - movedAt > STILL_MS) {
    still.value = true;
    showHow(run);
  }
  if (!card.value) return;
  const { offsetWidth, offsetHeight } = card.value;
  if (
    offsetWidth !== cardSize.value.width ||
    offsetHeight !== cardSize.value.height
  ) {
    cardSize.value = { width: offsetWidth, height: offsetHeight };
    reveal = true;
  }
};

const enter = async () => {
  run += 1;
  target = null;
  reveal = true;
  still.value = false;
  pointer.value = null;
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
    current.before(stage.value?.$el);
    if (tries && (current.demo || current.target) && !findTarget())
      setTimeout(() => prepare(tries - 1), 500);
  };
  prepare(10);
};
const finish = async () => {
  run += 1;
  shown.value = false;
  if (!props.replay) {
    remember(STEP_KEY, null);
    updateUISettings({ [NEWS_KEY]: LAST_RELEASE });
  }
  if (cameFrom && route.fullPath !== cameFrom) router.push(cameFrom);
  emit('done');
};
// Allowed in the middle of a step: no more waiting to go on.
watch(canLeave, allowed => {
  if (allowed) canGo.value = true;
});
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
  run += 1;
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
      <template v-if="stagePlace">
        <div v-if="stagePlace.kind === 'window'" class="news__back" />
        <NewsStage
          ref="stage"
          :key="step.demo.scene"
          :scene="step.demo.scene"
          :place="stagePlace"
        />
      </template>
      <div
        class="news__veil"
        :class="{ 'is-over-stage': stagePlace?.kind === 'window' }"
        :style="{ clipPath: veil }"
      />
      <svg
        v-if="still && ring"
        :key="index"
        class="news__ink"
        aria-hidden="true"
      >
        <path class="news__pulse" :d="ring" />
        <path class="news__ring" :d="ring" pathLength="1" />
        <template v-if="arrow">
          <path class="news__line is-shade" :d="arrow.line" pathLength="1" />
          <path class="news__line" :d="arrow.line" pathLength="1" />
          <path class="news__head is-shade" :d="arrow.head" />
          <path class="news__head" :d="arrow.head" />
        </template>
      </svg>
      <span
        v-if="pointer"
        class="news__pointer"
        :class="{ 'is-pressed': pointer.pressed }"
        :style="{ transform: `translate(${pointer.x}px, ${pointer.y}px)` }"
        aria-hidden="true"
      >
        <i />
        <svg viewBox="0 0 24 24">
          <path d="M5 2.5v16.2l4.3-3.9 2.7 6.3 3-1.3-2.7-6.2h5.9z" />
        </svg>
      </span>

      <section
        ref="card"
        class="news__card"
        :class="{ 'is-docked': stagePlace && view.width < WIDE }"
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
        <div :key="index" class="news__words" aria-live="polite">
          <h2 id="news-title">{{ step.title }}</h2>
          <p v-if="step.body">{{ step.body }}</p>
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
        <!-- Kelvin and who he chose in Equipe: everybody else goes through the steps. -->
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

/* The rest of the screen, out of focus, with a clear window over the target. */
.news__veil,
.news__back {
  position: absolute;
  inset: 0;
  background: rgb(24 16 10 / 0.42);
  backdrop-filter: blur(7px) saturate(0.85);
}

.news__veil {
  pointer-events: none;
  transition: clip-path 360ms var(--f-ease);
}

/* The example stays recognisable behind it: only the page is really blurred. */
.news__veil.is-over-stage {
  background: rgb(24 16 10 / 0.34);
  backdrop-filter: blur(2.5px) saturate(0.9);
}

.news__back {
  background: rgb(24 16 10 / 0.3);
  backdrop-filter: blur(10px) saturate(0.85);
}

.news__ink {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  overflow: visible;
  pointer-events: none;
  fill: none;
  stroke: var(--rotta-accent-top, #ba6b42);
  stroke-linecap: round;
  stroke-linejoin: round;
}

.news__ring {
  stroke-width: 3.5;
  stroke-dasharray: 1;
  animation: news-draw 620ms var(--f-ease) both;
}

.news__pulse {
  stroke-width: 3;
  opacity: 0;
  animation: news-pulse 1500ms 620ms ease-out 3;
}

/* A light edge keeps the arrow readable over any colour. */
.news__line,
.news__head {
  stroke-width: 4;
}

.news__line.is-shade,
.news__head.is-shade {
  stroke: #fff8f0;
  stroke-width: 8;
}

.news__line {
  stroke-dasharray: 1;
  animation: news-draw 460ms 380ms var(--f-ease) both;
}

.news__head {
  animation: news-show 160ms 760ms ease-out both;
}

@keyframes news-draw {
  from {
    stroke-dashoffset: 1;
  }

  to {
    stroke-dashoffset: 0;
  }
}

@keyframes news-show {
  from {
    opacity: 0;
  }
}

@keyframes news-pulse {
  from {
    opacity: 0.7;
    stroke-width: 3;
  }

  to {
    opacity: 0;
    stroke-width: 20;
  }
}

.news__pointer {
  position: absolute;
  top: 0;
  left: 0;
  pointer-events: none;
  transition: transform 620ms var(--f-ease);
}

.news__pointer svg {
  position: absolute;
  top: -3px;
  left: -6px;
  width: 1.875rem;
  height: 1.875rem;
  fill: #1f1b16;
  stroke: #fff;
  stroke-width: 1.6;
  filter: drop-shadow(0 3px 5px rgb(0 0 0 / 0.35));
  transition: transform 130ms ease-out;
}

.news__pointer.is-pressed svg {
  transform: scale(0.84);
}

.news__pointer i {
  position: absolute;
  top: -1.125rem;
  left: -1.125rem;
  width: 2.25rem;
  height: 2.25rem;
  background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.5);
  border-radius: 999px;
  opacity: 0;
  transform: scale(0.3);
  transition:
    opacity 220ms ease-out,
    transform 220ms ease-out;
}

.news__pointer.is-pressed i {
  opacity: 1;
  transform: none;
}

.news__words {
  animation: news-words 260ms var(--f-ease) both;
}

@keyframes news-words {
  from {
    opacity: 0;
    transform: translateY(6px);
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

.news__card.is-docked {
  max-height: 54dvh;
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
  .news__veil {
    transition: none;
  }

  .news__ring,
  .news__line,
  .news__head,
  .news__words {
    animation: none;
  }

  .news__pulse {
    display: none;
  }
}
</style>

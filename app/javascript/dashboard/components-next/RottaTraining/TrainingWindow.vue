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
import RottaTrainingAPI from 'dashboard/api/rottaTraining';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { teamWindow } from 'dashboard/helper/rottaTeam';
import {
  closeTraining,
  finishTraining,
  firstName,
  pagesOf,
  pageToOpen,
  training,
  withName,
} from 'dashboard/helper/rottaTraining';
import { LAST_RELEASE, NEWS_KEY } from '../RottaNews/newsConfig';
import ConversationScene from './ConversationScene.vue';
import RealScene from './RealScene.vue';
import TrainingFacts from './TrainingFacts.vue';
import TrainingHero from './TrainingHero.vue';
import TrainingPeople from './TrainingPeople.vue';
import TrainingQuestions from './TrainingQuestions.vue';
import TrainingRoute from './TrainingRoute.vue';
import TrainingSort from './TrainingSort.vue';
import { chaptersFor, EXAM } from './trainingLessons';
import '../RottaPayments/tokens.css';

// "Integração", over the whole chat: the chapters at the side, one thing at a
// time in the middle. Going on asks for what the page teaches; going back is
// always free.
const isReal = training.mode === 'do';
const currentUser = useMapGetter('getCurrentUser');
const { updateUISettings } = useUISettings();
const name = firstName(currentUser.value?.available_name);
const chapters = chaptersFor(teamWindow.can);
const pages = pagesOf(chapters);
const seed = (currentUser.value?.id || 1) * 97 + 11;

const done = ref(isReal ? [...(training.state?.done || [])] : []);
const at = ref(isReal ? pageToOpen(pages, training.state) : 0);
const ready = ref(new Set());
const grade = ref(null);
const busy = ref(false);
const isBack = ref(false);
const main = ref(null);
const root = ref(null);

const page = computed(() => pages[at.value]);
const block = computed(() => page.value.block);
const isEnd = computed(() => at.value === pages.length - 1);
// Already finished before: nothing to prove again.
const isSeen = ({ chapter }) =>
  chapter.key !== 'exam' && done.value.includes(chapter.key);
const canGo = computed(
  () => !isReal || ready.value.has(page.value.id) || isSeen(page.value)
);
const stateOf = (chapter, index) => {
  if (index === page.value.at) return 'now';
  return done.value.includes(chapter.key) || index < page.value.at
    ? 'done'
    : '';
};
const canJump = (chapter, index) =>
  !isReal || index <= page.value.at || done.value.includes(chapter.key);
const questions = computed(() => {
  const { type } = block.value;
  if (type === 'exam') return EXAM;
  return type === 'reply' ? block.value.cases : block.value.questions;
});
const why = computed(
  () =>
    ({
      scene: 'Assista até o fim para continuar',
      real: 'Assista até o fim para continuar',
      hunt: 'Encontre tudo para continuar',
      route: 'Veja todas as paradas para continuar',
      sort: 'Responda todas para continuar',
      reply: 'Responda a todos para continuar',
      quiz: 'Acerte para continuar',
      exam: 'Termine a prova para continuar',
    })[block.value.type] || ''
);

// ---------- how long and how many wrong answers, by chapter ----------
// A page left open while answering somebody does not count as an hour.
const MOST_ON_PAGE = 300;
const stats = JSON.parse(JSON.stringify(training.state?.stats || {}));
let since = Date.now();
const count = (key, field, value) => {
  const old = stats[key] || { seconds: 0, misses: 0 };
  stats[key] = { ...old, [field]: old[field] + value };
};
const miss = () => count(page.value.chapter.key, 'misses', 1);
const spend = () => {
  const seconds = Math.round((Date.now() - since) / 1000);
  count(page.value.chapter.key, 'seconds', Math.min(seconds, MOST_ON_PAGE));
  since = Date.now();
};
const save = () => {
  if (!isReal) return;
  // The place where the person is never stops them.
  RottaTrainingAPI.save(page.value.id, done.value, stats).catch(() => {});
};
const show = async (to, back = false) => {
  isBack.value = back;
  spend();
  at.value = to;
  save();
  await nextTick();
  if (main.value) main.value.scrollTop = 0;
  main.value?.querySelector('h2')?.focus({ preventScroll: true });
};
const grades = value => {
  grade.value = value;
};
const sendGrade = async () => {
  busy.value = true;
  try {
    spend();
    await RottaTrainingAPI.save(page.value.id, done.value, stats);
    const { data } = await RottaTrainingAPI.finish(
      grade.value.score,
      grade.value.total
    );
    finishTraining(data.training);
    // What is new so far was taught here.
    updateUISettings({ [NEWS_KEY]: LAST_RELEASE });
    return true;
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        'Não consegui guardar a sua nota. Confira a internet e toque de novo.'
    );
    return false;
  } finally {
    busy.value = false;
  }
};
const next = async () => {
  if (!canGo.value || busy.value) return;
  if (isEnd.value) {
    closeTraining();
    return;
  }
  if (isReal && block.value.type === 'exam' && !(await sendGrade())) return;
  if (page.value.isLast && !done.value.includes(page.value.chapter.key))
    done.value = [...done.value, page.value.chapter.key];
  show(at.value + 1);
};
const jump = index =>
  show(
    pages.findIndex(one => one.at === index),
    index < page.value.at
  );
const nextName = computed(() => {
  if (isEnd.value) return isReal ? 'Começar a atender' : 'Fechar';
  if (!at.value) return 'Vamos começar';
  return 'Continuar';
});
const leaveName = computed(() =>
  isReal && !isEnd.value ? 'Continuar depois' : 'Fechar'
);
const leave = () => {
  spend();
  if (training.state?.pending) save();
  if (isReal && !isEnd.value)
    useAlert('Guardei onde você parou. A integração volta em 1 hora.');
  closeTraining();
};

const onKey = event => {
  if (document.querySelector('dialog:modal')) return;
  if (event.key === 'Escape') {
    event.preventDefault();
    leave();
  } else if (event.key === 'Tab') {
    const all = [
      ...root.value.querySelectorAll('button:not(:disabled)'),
    ].filter(
      button => button.getClientRects().length && !button.closest('[inert]')
    );
    const index = all.indexOf(document.activeElement);
    const isOut = event.shiftKey ? index <= 0 : index === all.length - 1;
    if (isOut) {
      event.preventDefault();
      all[event.shiftKey ? all.length - 1 : 0]?.focus();
    }
  }
  // The shortcuts of the chat stay quiet underneath.
  event.stopPropagation();
};
onMounted(() => {
  document.addEventListener('keydown', onKey, true);
  main.value?.querySelector('h2')?.focus({ preventScroll: true });
  save();
});
onBeforeUnmount(() => document.removeEventListener('keydown', onKey, true));
watch(
  () => training.mode,
  () => {
    ready.value = new Set();
  }
);
const setReady = () => {
  ready.value = new Set([...ready.value, page.value.id]);
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div
    ref="root"
    class="rotta-fin tw"
    role="dialog"
    aria-modal="true"
    aria-label="Integração"
    :style="{ '--part': (at + 1) / pages.length }"
  >
    <aside>
      <header>
        <b>Integração</b>
        <small>{{ page.at + 1 }} de {{ chapters.length }}</small>
        <button type="button" class="tw__leave is-phone" @click="leave">
          {{ leaveName }}
        </button>
      </header>
      <div class="tw__bar" aria-hidden="true"><i /></div>
      <ol>
        <li
          v-for="(chapter, index) in chapters"
          :key="chapter.key"
          :class="stateOf(chapter, index) && `is-${stateOf(chapter, index)}`"
        >
          <button
            type="button"
            :disabled="!canJump(chapter, index)"
            :aria-current="index === page.at ? 'step' : undefined"
            @click="jump(index)"
          >
            <span aria-hidden="true">
              <Icon
                :icon="
                  stateOf(chapter, index) === 'done'
                    ? 'i-lucide-check'
                    : chapter.icon
                "
              />
            </span>
            {{ chapter.name }}
          </button>
        </li>
      </ol>
      <button type="button" class="tw__leave" @click="leave">
        {{ leaveName }}
      </button>
    </aside>
    <main>
      <div ref="main" class="tw__scroll">
        <section :key="page.id" :class="{ 'is-back': isBack }">
          <TrainingHero
            v-if="block.type === 'hero' || block.type === 'end'"
            :arrived="block.type === 'end'"
            class="tw__hero"
            @ready="setReady"
          />
          <h2 tabindex="-1">{{ withName(page.title, name) }}</h2>
          <p v-if="page.text" class="tw__text">
            {{ withName(page.text, name, EXAM.length) }}
          </p>
          <div class="tw__block">
            <TrainingPeople
              v-if="block.type === 'people'"
              :people="block.people"
              @ready="setReady"
            />
            <TrainingFacts
              v-else-if="block.type === 'facts' || block.type === 'end'"
              :facts="block.facts || block.day"
              :ordered="block.type === 'end'"
              @ready="setReady"
            />
            <TrainingRoute
              v-else-if="block.type === 'route'"
              :stops="block.stops"
              @ready="setReady"
            />
            <ConversationScene
              v-else-if="block.type === 'scene' || block.type === 'hunt'"
              :name="block.name"
              :label="block.label"
              :parts="block.parts"
              :steps="block.steps"
              :asks="block.asks"
              @ready="setReady"
              @miss="miss"
            />
            <RealScene
              v-else-if="block.type === 'real'"
              :steps="block.steps"
              :corner="block.corner"
              @ready="setReady"
            />
            <TrainingSort
              v-else-if="block.type === 'sort'"
              :yes="block.yes"
              :no="block.no"
              :cards="block.cards"
              @ready="setReady"
              @miss="miss"
            />
            <TrainingQuestions
              v-else-if="questions"
              :questions="questions"
              :exam="block.type === 'exam'"
              :keep="isReal"
              :seed="seed"
              @graded="grades"
              @ready="setReady"
              @miss="miss"
            />
          </div>
          <p v-if="page.note" class="tw__note">{{ page.note }}</p>
        </section>
      </div>
      <footer>
        <button
          v-if="at && !isEnd"
          type="button"
          class="fin-btn"
          @click="show(at - 1, true)"
        >
          Voltar
        </button>
        <small role="status">{{ canGo ? '' : why }}</small>
        <button
          type="button"
          class="fin-btn is-main"
          :disabled="!canGo || busy"
          data-testid="training-next"
          @click="next"
        >
          {{ busy ? 'Guardando…' : nextName }}
        </button>
      </footer>
    </main>
  </div>
</template>

<style scoped>
.tw {
  position: fixed;
  inset: 0;
  z-index: 9998;
  display: grid;
  grid-template-columns: 17rem minmax(0, 1fr);
  font-size: 1rem;
  color: var(--f-ink-2);
  background: var(--f-paper);
  animation: tw-open 320ms ease;
}

.tw aside {
  display: flex;
  flex-direction: column;
  min-height: 0;
  padding: 1.5rem 1rem;
  border-inline-end: 0.5px solid var(--f-line);
}

.tw aside header {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  padding: 0 0.5rem;
}

.tw aside header b {
  font-size: 1.125rem;
  font-weight: 700;
  color: var(--f-ink);
}

.tw aside header small {
  font-size: 0.8125rem;
}

.tw__bar {
  height: 0.3125rem;
  margin: 0.875rem 0.5rem 1rem;
  overflow: hidden;
  background: var(--f-line);
  border-radius: 999px;
}

.tw__bar i {
  display: block;
  height: 100%;
  background: var(--f-accent);
  border-radius: inherit;
  transform: scaleX(var(--part));
  transform-origin: left;
  transition: transform 520ms var(--f-ease);
}

.tw ol {
  flex: 1;
  min-height: 0;
  padding: 0;
  margin: 0;
  overflow-y: auto;
  list-style: none;
}

.tw li button {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  min-height: 2.75rem;
  padding: 0.25rem 0.5rem;
  font-size: 0.9375rem;
  color: var(--f-ink-2);
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.tw li button > span {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.875rem;
  height: 1.875rem;
  background: var(--f-field);
  border-radius: 0.5625rem;
}

.tw .is-done button {
  color: var(--f-ink);
}

.tw .is-done button > span {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.tw .is-now button {
  font-weight: 650;
  color: var(--f-ink);
  background: var(--f-field);
}

.tw .is-now button > span {
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
}

.tw__leave {
  min-height: 2.75rem;
  margin-top: 0.75rem;
  font-size: 0.9375rem;
  font-weight: 550;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.tw__leave.is-phone {
  display: none;
}

.tw main {
  display: flex;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
}

.tw__scroll {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
}

.tw section {
  width: min(100%, 50rem);
  padding: 2.5rem 2rem;
  margin: 0 auto;
  animation: tw-page 360ms var(--f-ease);
}

.tw section.is-back {
  animation-name: tw-back;
}

.tw__hero {
  margin-bottom: 1.75rem;
}

.tw h2 {
  max-width: 24ch;
  margin: 0;
  font-size: clamp(1.625rem, 3.2vw, 2.125rem);
  font-weight: 720;
  line-height: 1.15;
  letter-spacing: -0.022em;
  color: var(--f-ink);
  text-wrap: balance;
  outline: none !important;
}

.tw__text {
  max-width: 60ch;
  margin: 0.75rem 0 0;
  font-size: 1.0625rem;
  line-height: 1.55;
  text-wrap: pretty;
}

.tw__block {
  margin-top: 1.5rem;
}

.tw__note {
  margin: 0;
  font-size: 0.9375rem;
}

.tw footer {
  display: flex;
  gap: 1rem;
  align-items: center;
  justify-content: flex-end;
  padding: 0.875rem 2rem;
  background: var(--f-paper);
  border-top: 0.5px solid var(--f-line);
}

.tw footer small {
  flex: 1;
  font-size: 0.875rem;
  text-align: end;
}

.tw footer .fin-btn {
  min-height: 2.875rem;
  padding: 0 1.25rem;
  font-size: 1rem;
}

.tw button:focus-visible {
  outline: 2px solid var(--f-accent);
  outline-offset: 2px;
}

@keyframes tw-open {
  from {
    opacity: 0;
  }
}

@keyframes tw-page {
  from {
    opacity: 0;
    transform: translateX(1.25rem);
  }
}

@keyframes tw-back {
  from {
    opacity: 0;
    transform: translateX(-1.25rem);
  }
}

@media (hover: hover) {
  .tw li button:hover:not(:disabled),
  .tw__leave:hover {
    background: var(--f-field);
  }
}

@media (max-width: 860px) {
  .tw {
    grid-template-rows: auto minmax(0, 1fr);
    grid-template-columns: minmax(0, 1fr);
  }

  .tw aside {
    padding: max(0.5rem, env(safe-area-inset-top)) 1rem 0;
    border: 0;
  }

  .tw aside header {
    align-items: center;
    padding: 0;
    gap: 0.625rem;
  }

  .tw aside header small {
    flex: 1;
  }

  .tw aside ol,
  .tw aside > .tw__leave {
    display: none;
  }

  .tw__leave.is-phone {
    display: block;
    padding: 0 0.25rem;
    margin: 0;
  }

  .tw__bar {
    margin: 0.375rem 0 0;
  }

  .tw section {
    padding: 1.25rem 1rem 1.5rem;
  }

  .tw footer {
    padding: 0.625rem 1rem max(0.625rem, env(safe-area-inset-bottom));
  }

  .tw footer small {
    font-size: 0.8125rem;
    line-height: 1.25;
  }
}

@media (prefers-reduced-motion: reduce) {
  .tw,
  .tw section {
    animation: none;
  }

  .tw__bar i {
    transition: none;
  }
}
</style>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref } from 'vue';
import RottaNewsAPI from 'dashboard/api/rottaNews';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { closeNews, replayNews } from 'dashboard/helper/rottaNews';
import RottaWindow from '../RottaWindow/RottaWindow.vue';
import {
  canSkipNews,
  isDeveloper,
  LAST_RELEASE,
  NEWS_KEY,
  pendingReleases,
  RELEASES,
  remember,
  STEP_KEY,
} from './newsConfig';
import { stepsOf } from './release';
import { dayName, dayOf, KINDS, RELEASE_INFO } from './releaseInfo';

// Everything that changed in the chat, day by day, the newest first. Each update
// opens to read here or is shown again on the screen, with the arrows.
const { uiSettings, updateUISettings } = useUISettings();
const currentUser = useMapGetter('getCurrentUser');
const isKelvin = computed(() => isDeveloper(currentUser.value));
const canSkip = computed(() => canSkipNews(currentUser.value));
const pending = computed(() => pendingReleases(uiSettings.value));

const updates = [...RELEASES].reverse().map(id => ({
  id,
  ...(RELEASE_INFO[id] || { kind: 'better', title: 'Atualização', text: '' }),
  steps: stepsOf([id]).filter(step => step.body || step.list),
}));
const kind = ref('');
const filters = [
  { key: '', name: 'Tudo' },
  ...Object.entries(KINDS)
    .map(([key, { plural }]) => ({ key, name: plural }))
    .filter(({ key }) => updates.some(update => update.kind === key)),
];
const days = computed(() => {
  const groups = new Map();
  updates
    .filter(update => !kind.value || update.kind === kind.value)
    .forEach(update => {
      const day = dayOf(update.id);
      groups.set(day, [...(groups.get(day) || []), update]);
    });
  return [...groups].map(([day, list]) => ({ day, name: dayName(day), list }));
});
const opened = ref(updates[0].id);
const toggle = id => {
  opened.value = opened.value === id ? '' : id;
};
const isNew = id => pending.value.includes(id);
const markAll = () => {
  remember(STEP_KEY, null);
  updateUISettings({ [NEWS_KEY]: LAST_RELEASE });
};

// Only for Kelvin: who has not gone through everything yet.
const people = ref([]);
onMounted(async () => {
  if (!isKelvin.value) return;
  try {
    const { data } = await RottaNewsAPI.readers();
    people.value = data.readers.map(({ id, name, seen }) => ({
      id,
      name,
      left: pendingReleases({ [NEWS_KEY]: seen }).length,
    }));
  } catch {
    // The list of updates does not depend on it.
  }
});
const progressOf = ({ left }) => {
  if (!left) return 'viu tudo';
  return left === 1 ? 'falta 1' : `faltam ${left}`;
};
</script>

<template>
  <RottaWindow
    label="Novidades"
    pill="Novidades"
    :width="640"
    :height="760"
    :min-width="400"
    :pill-slot="3"
    storage-key="rotta_news_window"
    @close="closeNews"
  >
    <template #center><strong class="nw__title">Novidades</strong></template>
    <template #pill-icon><span class="i-lucide-gift size-4" /></template>

    <div class="nw">
      <div v-if="canSkip && pending.length" class="nw__pending" role="status">
        <span>
          {{
            pending.length === 1
              ? 'Você ainda não viu 1 atualização.'
              : `Você ainda não viu ${pending.length} atualizações.`
          }}
        </span>
        <button type="button" class="fin-btn is-main" @click="markAll">
          Marcar como já vi
        </button>
      </div>

      <section v-if="people.length" class="nw__team" aria-label="Quem já viu">
        <h3>Quem já viu</h3>
        <ul>
          <li
            v-for="person in people"
            :key="person.id"
            :class="{ 'is-late': person.left }"
          >
            <span
              class="size-3.5"
              :class="
                person.left ? 'i-lucide-clock-3' : 'i-lucide-circle-check'
              "
              aria-hidden="true"
            />
            <b>{{ person.name }}</b> {{ progressOf(person) }}
          </li>
        </ul>
      </section>

      <div class="nw__filters" role="group" aria-label="Mostrar">
        <button
          v-for="filter in filters"
          :key="filter.key"
          type="button"
          :class="{ 'is-on': kind === filter.key }"
          :aria-pressed="kind === filter.key"
          @click="kind = filter.key"
        >
          {{ filter.name }}
        </button>
      </div>

      <section v-for="group in days" :key="group.day" class="nw__day">
        <h3>{{ group.name }}</h3>
        <ul class="nw__list">
          <li v-for="update in group.list" :key="update.id" class="nw__item">
            <button
              type="button"
              class="nw__head"
              :aria-expanded="opened === update.id"
              @click="toggle(update.id)"
            >
              <span
                class="nw__tile"
                :class="`is-${update.kind}`"
                aria-hidden="true"
              >
                <span :class="update.icon" class="size-4" />
              </span>
              <span class="nw__name">
                <span class="nw__line">
                  <strong>{{ update.title }}</strong>
                  <i v-if="isNew(update.id)">Não visto</i>
                </span>
                <span class="nw__text">{{ update.text }}</span>
              </span>
              <span class="nw__kind" :class="`is-${update.kind}`">
                {{ KINDS[update.kind].name }}
              </span>
              <span
                class="nw__arrow i-lucide-chevron-down size-4"
                aria-hidden="true"
              />
            </button>
            <div v-if="opened === update.id" class="nw__steps">
              <article v-for="step in update.steps" :key="step.title">
                <h4>{{ step.title }}</h4>
                <p v-if="step.body">{{ step.body }}</p>
                <ul v-if="step.list">
                  <li v-for="[icon, text] in step.list" :key="text">
                    <span :class="icon" class="size-3.5" aria-hidden="true" />
                    {{ text }}
                  </li>
                </ul>
              </article>
              <button
                type="button"
                class="fin-btn"
                @click="replayNews(update.id)"
              >
                <span class="i-lucide-play size-3.5" aria-hidden="true" />
                Mostrar na tela
              </button>
            </div>
          </li>
        </ul>
      </section>
    </div>
  </RottaWindow>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.nw {
  display: flex;
  flex-direction: column;
  gap: 1.25rem;
  padding: 0.125rem 0.5rem 0.75rem;
}

.nw__title {
  font-size: 0.9375rem;
  font-weight: 650;
}

.nw h3 {
  margin: 0 0 0.5rem 0.25rem;
  font-size: 0.8125rem;
  font-weight: 650;
  color: var(--f-ink-2);
}

.nw__pending {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem 1rem;
  align-items: center;
  justify-content: space-between;
  padding: 0.75rem 0.875rem;
  font-size: 0.875rem;
  font-weight: 600;
  background: var(--f-accent-soft);
  border-radius: 0.875rem;
}

.nw__team ul {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.nw__team li {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 2rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  color: var(--f-sage);
  background: var(--f-sage-soft);
  border-radius: 999px;
}

.nw__team li.is-late {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

.nw__team b {
  font-weight: 600;
  color: var(--f-ink);
}

/* The segmented control of macOS. */
.nw__filters {
  display: flex;
  align-self: flex-start;
  max-width: 100%;
  padding: 0.1875rem;
  overflow-x: auto;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.nw__filters button {
  flex: 0 0 auto;
  min-height: 1.875rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
}

.nw__filters .is-on {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow: 0 1px 3px rgb(40 25 10 / 0.16);
}

:global(.dark .nw__filters .is-on) {
  background: rgb(255 255 255 / 0.16);
}

.nw__list {
  padding: 0;
  margin: 0;
  overflow: hidden;
  list-style: none;
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow: 0 0 0 1px var(--f-line);
}

.nw__item + .nw__item {
  border-top: 1px solid var(--f-line);
}

.nw__head {
  display: grid;
  grid-template-columns: 2rem minmax(0, 1fr) auto 1rem;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  padding: 0.75rem 0.875rem;
  color: inherit;
  text-align: start;
  background: transparent;
  border: 0;
}

.nw__tile {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 2rem;
  color: #fff;
  border-radius: 0.5625rem;
}

.nw__tile.is-new {
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
}

.nw__tile.is-better {
  background: linear-gradient(180deg, #41946c, #2f7a57);
}

.nw__tile.is-fix {
  background: linear-gradient(180deg, #a87a2c, #8a5f17);
}

.nw__name {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  min-width: 0;
}

.nw__line {
  display: flex;
  flex-wrap: wrap;
  gap: 0.125rem 0.5rem;
  align-items: center;
}

.nw__line strong {
  font-size: 0.875rem;
  font-weight: 650;
  color: var(--f-ink);
}

.nw__line i {
  padding: 0.0625rem 0.4375rem;
  font-size: 0.6875rem;
  font-style: normal;
  font-weight: 650;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
}

.nw__text {
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.nw__kind {
  font-size: 0.75rem;
  font-weight: 600;
}

.nw__kind.is-new {
  color: var(--f-accent);
}

.nw__kind.is-better {
  color: var(--f-sage);
}

.nw__kind.is-fix {
  color: var(--f-amber);
}

.nw__arrow {
  color: var(--f-ink-3);
  transition: transform 160ms var(--f-ease);
}

.nw__head[aria-expanded='true'] .nw__arrow {
  transform: rotate(180deg);
}

.nw__steps {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  align-items: flex-start;
  padding: 0.25rem 0.875rem 1rem 3.625rem;
  animation: nw-in 180ms var(--f-ease);
}

.nw__steps h4 {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 650;
  color: var(--f-ink);
}

.nw__steps p {
  max-width: 62ch;
  margin: 0.125rem 0 0;
  font-size: 0.8125rem;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.nw__steps ul {
  display: grid;
  gap: 0.3125rem;
  padding: 0;
  margin: 0.375rem 0 0;
  list-style: none;
}

.nw__steps li {
  display: grid;
  grid-template-columns: 0.875rem minmax(0, 1fr);
  gap: 0.5rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.nw__steps li > span {
  margin-top: 0.1875rem;
  color: var(--f-accent);
}

.nw button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -2px;
}

@keyframes nw-in {
  from {
    opacity: 0;
    transform: translateY(-0.25rem);
  }
}

@container (max-width: 30rem) {
  .nw__head {
    grid-template-columns: 2rem minmax(0, 1fr) 1rem;
  }

  .nw__kind {
    display: none;
  }

  .nw__steps {
    padding-inline-start: 0.875rem;
  }
}

@media (pointer: coarse) {
  .nw__filters button {
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .nw__steps,
  .nw__arrow {
    transition: none;
    animation: none;
  }
}
</style>

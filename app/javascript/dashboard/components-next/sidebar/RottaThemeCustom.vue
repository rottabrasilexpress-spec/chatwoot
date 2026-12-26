<script setup>
import { computed, nextTick, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';
import {
  CUSTOM_FIELDS,
  customTheme,
  optionOf,
  startFrom,
} from 'dashboard/helper/rottaCustomTheme';
import {
  colorChart,
  colorDistance,
  freeOption,
} from 'dashboard/helper/rottaFreeColor';
import { hex, lum, toLch, toRgb } from 'dashboard/helper/rottaThemeTokens';
import RottaThemePreview from './RottaThemePreview.vue';

// One row per part of the chat: the picks that match, and "mais cores", which
// opens the wide chart and the free picker of that part. The page changes at
// each pick; the drawing shows it where the panel covers the page.
defineProps({ mode: { type: String, required: true } });

const { t } = useI18n();
const { customColors, pickColor, applyColors } = useRottaTheme();

const part = ref('');
const undone = ref(null);
const opened = ref('');
const rowsRef = ref(null);
const theme = computed(() => customTheme(customColors.value));
const fields = computed(() =>
  CUSTOM_FIELDS.map(field => ({
    ...field,
    label: t(`ROTTA_THEME.PARTS.${field.id.toUpperCase()}`),
    picked: optionOf(field, customColors.value[field.id]),
  }))
);
// The dark backgrounds are close to each other. A thin ring in the middle tone
// of the same hue tells a green from a blue at a glance.
const BACKGROUNDS = ['side', 'list', 'bar', 'canvas', 'in', 'field'];
const middleTone = color => {
  const { c, h } = toLch(hex(color));
  return `rgb(${toRgb({ l: 0.68, c: Math.min(0.08, c * 4.5), h }).join(' ')})`;
};
const inkOn = color => (lum(hex(color)) > 0.35 ? '#1c1c1c' : '#fff');

const chart = computed(() =>
  opened.value
    ? colorChart(opened.value)
        .flat()
        .map(({ key, color }) => ({
          color,
          name: t(`ROTTA_THEME.HUES.${key}`),
          option: freeOption(opened.value, color),
        }))
    : []
);
const toggleMore = async id => {
  opened.value = opened.value === id ? '' : id;
  await nextTick();
  rowsRef.value
    ?.querySelector('.rotta-theme-more')
    ?.scrollIntoView?.({ block: 'nearest', behavior: 'smooth' });
};
const pickedName = field =>
  field.picked.isFree ? t('ROTTA_THEME.CUSTOM.MINE') : field.picked.name;

// Any colour is allowed; two parts that melt into each other only get a notice.
const TWINS = [
  ['out', 'canvas', 'OUT_CANVAS', 3],
  ['in', 'canvas', 'IN_CANVAS', 2.5],
  ['out', 'in', 'OUT_IN', 4],
];
const twin = computed(() => {
  const colors = theme.value.light;
  const free = CUSTOM_FIELDS.filter(({ id }) =>
    customColors.value[id].startsWith('#')
  ).map(({ id }) => id);
  const found = TWINS.find(
    ([a, b, , min]) =>
      (free.includes(a) || free.includes(b)) &&
      colorDistance(colors[a], colors[b]) < min
  );
  return found ? t(`ROTTA_THEME.CUSTOM.TWINS.${found[2]}`) : '';
});

const pickFree = (id, color) => {
  undone.value = null;
  pickColor(id, color.toLowerCase());
};

const pick = (field, option) => {
  undone.value = null;
  pickColor(field.id, option.id);
};

// Starting over throws the picks away, so it can be taken back.
const startOver = () => {
  const previous = customColors.value;
  applyColors(undone.value || startFrom('atual'));
  undone.value = undone.value ? null : previous;
};
</script>

<template>
  <div class="rotta-theme-custom">
    <div class="rotta-theme-custom__preview">
      <RottaThemePreview :colors="theme[mode]" :part="part" large />
    </div>

    <div ref="rowsRef" class="rotta-theme-custom__rows">
      <div
        v-for="field in fields"
        :key="field.id"
        role="radiogroup"
        class="rotta-theme-row"
        :aria-label="field.label"
        :data-part="field.id"
        @pointerenter="part = field.id"
        @pointerleave="part = ''"
        @focusin="part = field.id"
      >
        <span class="rotta-theme-row__text">
          <strong>{{ field.label }}</strong>
          <span>{{ pickedName(field) }}</span>
        </span>
        <span class="rotta-theme-row__options">
          <label
            v-for="option in field.options"
            :key="option.id"
            :title="option.name"
            :class="{ 'is-on': option.id === field.picked.id }"
          >
            <input
              type="radio"
              class="sr-only"
              :name="`rotta-color-${field.id}`"
              :value="option.id"
              :checked="option.id === field.picked.id"
              :aria-label="option.name"
              @change="pick(field, option)"
            />
            <span
              class="rotta-theme-swatch"
              :class="{
                'is-ringed': mode === 'dark' && BACKGROUNDS.includes(field.id),
              }"
              :style="{
                background: option[mode],
                color: inkOn(option[mode]),
                '--tone': middleTone(option.light),
              }"
              aria-hidden="true"
            >
              <span class="i-ph-check-bold" />
            </span>
          </label>
          <button
            type="button"
            class="rotta-theme-wheel"
            :class="{ 'is-on': field.picked.isFree }"
            :title="t('ROTTA_THEME.CUSTOM.MORE')"
            :aria-label="
              t('ROTTA_THEME.CUSTOM.MORE_FOR', { part: field.label })
            "
            :aria-expanded="opened === field.id"
            @click="toggleMore(field.id)"
          >
            <span
              :style="
                field.picked.isFree
                  ? { '--mine': field.picked[mode] }
                  : { '--mine': 'transparent' }
              "
              aria-hidden="true"
            />
          </button>
        </span>
        <div v-if="opened === field.id" class="rotta-theme-more">
          <div class="rotta-theme-chart">
            <button
              v-for="tone in chart"
              :key="tone.color"
              type="button"
              :title="tone.name"
              :aria-label="`${tone.name} ${tone.color}`"
              :aria-pressed="field.picked.id === tone.color"
              :style="{
                background: tone.option[mode],
                color: inkOn(tone.option[mode]),
              }"
              @click="pickFree(field.id, tone.color)"
            >
              <span
                v-if="field.picked.id === tone.color"
                class="i-ph-check-bold"
                aria-hidden="true"
              />
            </button>
          </div>
          <label class="rotta-theme-any">
            <input
              type="color"
              :value="field.picked.light"
              @change="pickFree(field.id, $event.target.value)"
            />
            <span>
              <strong>{{ t('ROTTA_THEME.CUSTOM.ANY') }}</strong>
              <span>{{ t('ROTTA_THEME.CUSTOM.ANY_HINT') }}</span>
            </span>
          </label>
        </div>
      </div>
    </div>

    <p v-if="twin" class="rotta-theme-custom__twin" role="status">
      <span class="i-lucide-info size-3.5" aria-hidden="true" />
      {{ twin }}
    </p>

    <footer class="rotta-theme-custom__foot">
      <span>{{ t('ROTTA_THEME.CUSTOM.NOTE') }}</span>
      <button type="button" @click="startOver">
        {{ t(`ROTTA_THEME.CUSTOM.${undone ? 'UNDO' : 'START_OVER'}`) }}
      </button>
    </footer>
  </div>
</template>

<style scoped lang="scss">
.rotta-theme-custom {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.rotta-theme-custom__rows {
  display: flex;
  flex-direction: column;
}

.rotta-theme-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  min-height: 2.625rem;
  padding: 0 0.25rem;

  & + & {
    border-block-start: 1px solid rgb(var(--slate-12) / 0.08);
  }
}

.rotta-theme-row__text {
  display: flex;
  flex: 1 1 0;
  flex-direction: column;
  min-width: 0;
  font-size: 0.6875rem;
  line-height: 1.3;

  strong {
    font-size: 0.8125rem;
    font-weight: 500;
  }

  span {
    color: rgb(var(--slate-11));
  }
}

/* Eight places in every row and the wheel at the end, so the colours line up
   from one to the next. */
.rotta-theme-row__options {
  display: grid;
  flex: 0 0 auto;
  grid-template-columns: repeat(9, 1.8125rem);

  label {
    display: grid;
    place-items: center;
    height: 2.25rem;
    margin: 0;
    cursor: pointer;
  }
}

.rotta-theme-wheel {
  display: grid;
  grid-column: 9;
  place-items: center;
  height: 2.25rem;
  border-radius: 0.625rem;

  > span {
    display: block;
    width: 1.375rem;
    height: 1.375rem;
    background: radial-gradient(circle, var(--mine) 0 52%, transparent 54%),
      conic-gradient(
        #c4675c,
        #c98f4e,
        #bfae55,
        #6f9f68,
        #4f9a9a,
        #5b83b8,
        #8a72b0,
        #b96a8f,
        #c4675c
      );
    border-radius: 999px;
    box-shadow: 0 0 0 1px rgb(var(--slate-12) / 0.12);
    transition: transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
  }

  &.is-on > span {
    box-shadow:
      0 0 0 2px rgb(var(--solid-1)),
      0 0 0 3.5px rgb(var(--slate-12) / 0.8);
  }

  &:active > span {
    transform: scale(0.92);
  }

  &[aria-expanded='true'] {
    background: rgb(var(--slate-12) / 0.1);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: -1px;
  }
}

.rotta-theme-more {
  flex: 1 0 100%;
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  margin: 0.125rem 0 0.75rem;
  padding: 0.625rem;
  background: rgb(var(--slate-12) / 0.05);
  border-radius: 0.875rem;
}

.rotta-theme-chart {
  display: grid;
  grid-template-columns: repeat(12, minmax(0, 1fr));
  gap: 0.25rem;

  button {
    display: grid;
    place-items: center;
    aspect-ratio: 1;
    min-width: 0;
    font-size: 0.75rem;
    border-radius: 0.4375rem;
    box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.14);
  }

  button[aria-pressed='true'] {
    box-shadow:
      0 0 0 1.5px rgb(var(--solid-1)),
      0 0 0 3px rgb(var(--slate-12) / 0.8);
  }

  button:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }
}

.rotta-theme-any {
  display: flex;
  align-items: center;
  gap: 0.625rem;
  min-height: 2.75rem;
  margin: 0;
  font-size: 0.6875rem;
  line-height: 1.35;
  cursor: pointer;

  input {
    flex: 0 0 auto;
    width: 2.75rem;
    height: 2rem;
    padding: 0.1875rem;
    margin: 0;
    background: rgb(var(--solid-1));
    border: 0;
    border-radius: 0.625rem;
    box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.16);
    cursor: pointer;
  }

  input::-webkit-color-swatch-wrapper {
    padding: 0;
  }

  input::-webkit-color-swatch {
    border: 0;
    border-radius: 0.4375rem;
  }

  input:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  > span {
    display: flex;
    flex-direction: column;
    color: rgb(var(--slate-11));
  }

  strong {
    color: rgb(var(--slate-12));
    font-size: 0.8125rem;
    font-weight: 600;
  }
}

.rotta-theme-custom__twin {
  display: flex;
  align-items: center;
  gap: 0.4375rem;
  margin: 0;
  padding: 0.5rem 0.625rem;
  color: rgb(var(--slate-12));
  font-size: 0.75rem;
  line-height: 1.35;
  background: rgb(var(--amber-9) / 0.18);
  border-radius: 0.625rem;

  > span {
    flex-shrink: 0;
  }
}

.rotta-theme-swatch {
  display: grid;
  place-items: center;
  width: 1.375rem;
  height: 1.375rem;
  font-size: 0.6875rem;
  border-radius: 999px;
  box-shadow:
    inset 0 0 0 1px rgb(0 0 0 / 0.14),
    0 0 0 1px rgb(var(--slate-12) / 0.12);
  transition: transform 160ms cubic-bezier(0.23, 1, 0.32, 1);

  > span {
    opacity: 0;
  }
}

.is-on .rotta-theme-swatch {
  box-shadow:
    inset 0 0 0 1px rgb(0 0 0 / 0.14),
    0 0 0 2px rgb(var(--solid-1)),
    0 0 0 3.5px rgb(var(--slate-12) / 0.8);

  > span {
    opacity: 1;
  }
}

.rotta-theme-swatch.is-ringed {
  border: 2px solid var(--tone);
}

label:active .rotta-theme-swatch {
  transform: scale(0.92);
}

@media (hover: hover) {
  label:not(.is-on):hover .rotta-theme-swatch {
    transform: scale(1.12);
  }
}

label:has(:focus-visible) {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -1px;
  border-radius: 0.625rem;
}

.rotta-theme-custom__foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  color: rgb(var(--slate-11));
  font-size: 0.6875rem;
  line-height: 1.35;

  button {
    flex-shrink: 0;
    min-height: 1.875rem;
    padding: 0 0.75rem;
    color: rgb(var(--slate-12));
    font-size: 0.75rem;
    font-weight: 600;
    background: rgb(var(--slate-12) / 0.08);
    border-radius: 999px;

    &:focus-visible {
      outline: 2px solid rgb(var(--brand));
      outline-offset: 1px;
    }
  }
}

/* On the phone the colours go under the name, one finger wide each, and the
   drawing stays in sight: the sheet covers the page. */
@media (max-width: 767px) {
  .rotta-theme-custom__preview {
    position: sticky;
    inset-block-start: 2rem;
    z-index: 2;
    margin: 0 -1rem;
    padding: 0.5rem 1rem;
    background: rgb(var(--solid-1));

    :deep(.is-large) {
      height: 8.5rem;
    }
  }

  .rotta-theme-row {
    flex-flow: column nowrap;
    align-items: stretch;
    gap: 0;
    padding: 0.625rem 0 0.125rem;
  }

  .rotta-theme-row__text {
    flex: 0 0 auto;
    flex-direction: row;
    align-items: baseline;
    justify-content: space-between;
    font-size: 0.8125rem;

    strong {
      font-size: 0.9375rem;
    }
  }

  .rotta-theme-row__options {
    grid-template-columns: repeat(9, minmax(0, 1fr));
    margin-inline: -0.375rem;

    label {
      height: 48px;
    }
  }

  .rotta-theme-wheel {
    height: 48px;

    > span {
      width: 30px;
      height: 30px;
    }
  }

  /* Eight in a line: each one is wide enough for the finger. */
  .rotta-theme-chart {
    grid-template-columns: repeat(8, minmax(0, 1fr));
    gap: 0.3125rem;
  }

  .rotta-theme-any {
    font-size: 0.75rem;

    input {
      width: 3.5rem;
      height: 2.75rem;
    }

    strong {
      font-size: 0.9375rem;
    }
  }

  .rotta-theme-swatch {
    width: 30px;
    height: 30px;
    font-size: 0.875rem;
  }

  .rotta-theme-custom__foot {
    padding-block-start: 0.5rem;
    font-size: 0.75rem;

    button {
      min-height: 44px;
      padding: 0 1rem;
      font-size: 0.875rem;
    }
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-theme-swatch {
    transition: none;
  }
}
</style>

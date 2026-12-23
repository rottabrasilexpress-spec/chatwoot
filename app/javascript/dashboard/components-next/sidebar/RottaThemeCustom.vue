<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';
import {
  CUSTOM_FIELDS,
  customTheme,
  startFrom,
} from 'dashboard/helper/rottaCustomTheme';
import { hex, lum, toLch, toRgb } from 'dashboard/helper/rottaThemeTokens';
import RottaThemePreview from './RottaThemePreview.vue';

// One row per part of the chat with the colours it can take. The page changes
// at each pick; the drawing shows it where the panel covers the page.
defineProps({ mode: { type: String, required: true } });

const { t } = useI18n();
const { customColors, pickColor, applyColors } = useRottaTheme();

const part = ref('');
const undone = ref(null);
const theme = computed(() => customTheme(customColors.value));
const fields = computed(() =>
  CUSTOM_FIELDS.map(field => ({
    ...field,
    label: t(`ROTTA_THEME.PARTS.${field.id.toUpperCase()}`),
    picked: field.options.find(
      option => option.id === customColors.value[field.id]
    ),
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

    <div class="rotta-theme-custom__rows">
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
          <span>{{ field.picked.name }}</span>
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
        </span>
      </div>
    </div>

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

/* Eight places in every row, so the colours line up from one to the next. */
.rotta-theme-row__options {
  display: grid;
  flex: 0 0 auto;
  grid-template-columns: repeat(8, 1.875rem);

  label {
    display: grid;
    place-items: center;
    height: 2.25rem;
    margin: 0;
    cursor: pointer;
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
    flex-direction: column;
    align-items: stretch;
    gap: 0;
    padding: 0.625rem 0 0.125rem;
  }

  .rotta-theme-row__text {
    flex-direction: row;
    align-items: baseline;
    justify-content: space-between;
    font-size: 0.8125rem;

    strong {
      font-size: 0.9375rem;
    }
  }

  .rotta-theme-row__options {
    grid-template-columns: repeat(8, minmax(0, 1fr));
    margin-inline: -0.375rem;

    label {
      height: 48px;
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

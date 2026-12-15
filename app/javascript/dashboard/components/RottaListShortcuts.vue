<script setup>
// Quick tabs above the conversation list: "Todas" plus the labels the team
// opens most. The set is chosen per agent and saved in their UI settings.
import { computed, ref } from 'vue';
import { onClickOutside } from '@vueuse/core';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  SIDEBAR_LABEL_DEFINITIONS,
  findSidebarLabel,
} from 'dashboard/store/modules/labels';
import {
  getLabelPresentationColor,
  getLabelPresentationTitle,
} from 'dashboard/helper/rottaLabelPresentation';

const props = defineProps({
  labels: { type: Array, default: () => [] },
  activeLabel: { type: String, default: '' },
});

const emit = defineEmits(['select']);

const SETTINGS_KEY = 'rotta_list_shortcuts';
const MAX_SHORTCUTS = 6;
const DEFAULT_KEYS = ['closedClients', 'budget', 'caioAttention'];
const FRIENDLY_NAMES = {
  budget: 'Orçamentos',
  caioAttention: 'Caio Atenção',
  contractIssuance: 'Emitir Contrato',
  closedClients: 'Clientes fechados',
  finalized: 'Finalizados',
};

const copy = {
  all: 'Todas',
  group: 'Atalhos da lista',
  customize: 'Personalizar atalhos',
  panelTitle: 'Atalhos da lista',
  panelHint: 'Escolha até 6 etiquetas para abrir com um clique.',
  restore: 'Restaurar padrão',
  done: 'Pronto',
  empty: 'Nenhuma etiqueta criada ainda.',
};

const { uiSettings, updateUISettings } = useUISettings();

const isPanelOpen = ref(false);
const panelRef = ref(null);
onClickOutside(panelRef, () => {
  isPanelOpen.value = false;
});

const validLabels = computed(() =>
  (Array.isArray(props.labels) ? props.labels : []).filter(
    label => label?.title
  )
);

const definitionFor = title =>
  SIDEBAR_LABEL_DEFINITIONS.find(definition =>
    definition.aliases.some(
      alias => alias.toLowerCase() === String(title).toLowerCase()
    )
  );

const nameFor = option => {
  const definition = definitionFor(option.title);
  return (definition && FRIENDLY_NAMES[definition.key]) || option.displayName;
};

const allOptions = computed(() =>
  validLabels.value.map(label => ({
    title: label.title,
    displayName: getLabelPresentationTitle(label),
    color: getLabelPresentationColor(label),
    count: Number(label.conversations_count) || 0,
  }))
);

const defaultTitles = computed(() =>
  DEFAULT_KEYS.map(key => {
    const definition = SIDEBAR_LABEL_DEFINITIONS.find(item => item.key === key);
    return findSidebarLabel(validLabels.value, definition)?.title;
  }).filter(Boolean)
);

const savedTitles = computed(() => {
  const saved = uiSettings.value?.[SETTINGS_KEY];
  return Array.isArray(saved) ? saved : null;
});

const selectedTitles = computed(() => savedTitles.value ?? defaultTitles.value);

const shortcuts = computed(() =>
  selectedTitles.value
    .map(title => allOptions.value.find(option => option.title === title))
    .filter(Boolean)
    .map(option => ({ ...option, name: nameFor(option) }))
);

const isSelected = title => selectedTitles.value.includes(title);
const isAtLimit = computed(() => selectedTitles.value.length >= MAX_SHORTCUTS);

const saveTitles = titles => {
  updateUISettings({ [SETTINGS_KEY]: titles });
};

const toggleShortcut = title => {
  if (isSelected(title)) {
    saveTitles(selectedTitles.value.filter(item => item !== title));
    return;
  }
  if (isAtLimit.value) return;
  saveTitles([...selectedTitles.value, title]);
};

const restoreDefaults = () => saveTitles([...defaultTitles.value]);

const isActive = title => props.activeLabel === title;
</script>

<template>
  <div ref="panelRef" class="rotta-shortcuts">
    <div class="rotta-shortcuts__row" role="tablist" :aria-label="copy.group">
      <button
        type="button"
        role="tab"
        class="rotta-shortcut"
        :class="{ 'is-active': !activeLabel }"
        :aria-selected="!activeLabel"
        @click="emit('select', '')"
      >
        {{ copy.all }}
      </button>
      <button
        v-for="shortcut in shortcuts"
        :key="shortcut.title"
        type="button"
        role="tab"
        class="rotta-shortcut"
        :class="{ 'is-active': isActive(shortcut.title) }"
        :style="{ '--rotta-shortcut-color': shortcut.color }"
        :aria-selected="isActive(shortcut.title)"
        :title="shortcut.displayName"
        @click="emit('select', shortcut.title)"
      >
        <span class="rotta-shortcut__dot" aria-hidden="true" />
        {{ shortcut.name }}
      </button>
      <button
        type="button"
        class="rotta-shortcuts__customize"
        :class="{ 'is-open': isPanelOpen }"
        :aria-label="copy.customize"
        :title="copy.customize"
        :aria-expanded="isPanelOpen"
        @click="isPanelOpen = !isPanelOpen"
      >
        <span class="i-lucide-sliders-horizontal size-3.5" aria-hidden="true" />
      </button>
    </div>

    <div
      v-if="isPanelOpen"
      class="rotta-shortcuts__panel"
      role="dialog"
      :aria-label="copy.panelTitle"
    >
      <div class="rotta-shortcuts__panel-head">
        <p class="rotta-shortcuts__panel-title">{{ copy.panelTitle }}</p>
        <p class="rotta-shortcuts__panel-hint">{{ copy.panelHint }}</p>
      </div>
      <ul v-if="allOptions.length" class="rotta-shortcuts__list">
        <li v-for="option in allOptions" :key="option.title">
          <label
            class="rotta-shortcuts__option"
            :class="{
              'is-disabled': !isSelected(option.title) && isAtLimit,
            }"
          >
            <input
              type="checkbox"
              class="rotta-shortcuts__check"
              :checked="isSelected(option.title)"
              :disabled="!isSelected(option.title) && isAtLimit"
              @change="toggleShortcut(option.title)"
            />
            <span
              class="rotta-shortcuts__swatch"
              :style="{ backgroundColor: option.color }"
              aria-hidden="true"
            />
            <span class="rotta-shortcuts__option-name">
              {{ option.displayName }}
            </span>
            <span v-if="option.count" class="rotta-shortcuts__option-count">
              {{ option.count }}
            </span>
          </label>
        </li>
      </ul>
      <p v-else class="rotta-shortcuts__empty">{{ copy.empty }}</p>
      <div class="rotta-shortcuts__panel-foot">
        <button
          type="button"
          class="rotta-shortcuts__link"
          @click="restoreDefaults"
        >
          {{ copy.restore }}
        </button>
        <button
          type="button"
          class="rotta-shortcuts__done"
          @click="isPanelOpen = false"
        >
          {{ copy.done }}
        </button>
      </div>
    </div>
  </div>
</template>

<style scoped>
.rotta-shortcuts {
  position: relative;
}

.rotta-shortcuts__row {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  overflow-x: auto;
  scrollbar-width: none;
}

.rotta-shortcuts__row::-webkit-scrollbar {
  display: none;
}

.rotta-shortcut {
  --rotta-shortcut-color: rgb(var(--brand));
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.375rem;
  height: 1.75rem;
  padding: 0 0.75rem;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 500;
  white-space: nowrap;
  border: 1px solid rgb(var(--slate-5));
  @apply text-n-slate-11 bg-n-solid-1;
  transition:
    background-color 120ms ease,
    color 120ms ease,
    border-color 120ms ease;
}

.rotta-shortcut:hover {
  border-color: rgb(var(--slate-7));
  @apply text-n-slate-12;
}

.rotta-shortcut__dot {
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 999px;
  background: var(--rotta-shortcut-color);
}

.rotta-shortcut.is-active {
  color: #fff;
  background: rgb(var(--brand));
  border-color: rgb(var(--brand));
}

.rotta-shortcut.is-active .rotta-shortcut__dot {
  box-shadow: 0 0 0 2px rgb(255 255 255 / 0.85);
}

.rotta-shortcut:focus-visible,
.rotta-shortcuts__customize:focus-visible,
.rotta-shortcuts__done:focus-visible,
.rotta-shortcuts__link:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-shortcuts__customize {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 999px;
  border: 1px dashed rgb(var(--slate-7));
  @apply text-n-slate-11;
  transition:
    background-color 120ms ease,
    color 120ms ease;
}

.rotta-shortcuts__customize:hover,
.rotta-shortcuts__customize.is-open {
  border-style: solid;
  @apply bg-n-alpha-2 text-n-slate-12;
}

.rotta-shortcuts__panel {
  position: absolute;
  top: calc(100% + 0.5rem);
  inset-inline-end: 0;
  z-index: 40;
  display: flex;
  flex-direction: column;
  width: min(18.5rem, 100%);
  max-height: 22rem;
  border-radius: 14px;
  border: 1px solid rgb(var(--slate-5));
  box-shadow:
    0 12px 32px rgb(11 20 26 / 0.14),
    0 2px 6px rgb(11 20 26 / 0.08);
  @apply bg-n-solid-1;
  animation: rotta-shortcuts-in 140ms ease-out;
}

.rotta-shortcuts__panel-head {
  padding: 0.75rem 0.875rem 0.5rem;
}

.rotta-shortcuts__panel-title {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.rotta-shortcuts__panel-hint {
  margin: 0.125rem 0 0;
  font-size: 0.75rem;
  @apply text-n-slate-11;
}

.rotta-shortcuts__list {
  flex: 1;
  min-height: 0;
  margin: 0;
  padding: 0 0.375rem;
  overflow-y: auto;
  list-style: none;
}

.rotta-shortcuts__option {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  min-height: 2.125rem;
  padding: 0 0.5rem;
  border-radius: 8px;
  cursor: pointer;
  font-size: 0.8125rem;
  @apply text-n-slate-12;
}

.rotta-shortcuts__option:hover {
  @apply bg-n-alpha-2;
}

.rotta-shortcuts__option.is-disabled {
  cursor: not-allowed;
  opacity: 0.5;
}

.rotta-shortcuts__check {
  width: 1rem;
  height: 1rem;
  margin: 0 !important;
  accent-color: rgb(var(--brand));
}

.rotta-shortcuts__swatch {
  flex-shrink: 0;
  width: 0.625rem;
  height: 0.625rem;
  border-radius: 999px;
}

.rotta-shortcuts__option-name {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-shortcuts__option-count {
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-10;
}

.rotta-shortcuts__empty {
  margin: 0;
  padding: 0.5rem 0.875rem;
  font-size: 0.8125rem;
  @apply text-n-slate-11;
}

.rotta-shortcuts__panel-foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.5rem 0.75rem 0.625rem;
  border-top: 1px solid rgb(var(--slate-4));
}

.rotta-shortcuts__link {
  font-size: 0.75rem;
  font-weight: 500;
  @apply text-n-slate-11 hover:text-n-slate-12;
}

.rotta-shortcuts__done {
  height: 1.75rem;
  padding: 0 0.875rem;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 600;
  color: #fff;
  background: rgb(var(--brand));
}

.rotta-shortcuts__done:hover {
  background: rgb(var(--blue-10));
}

@keyframes rotta-shortcuts-in {
  from {
    opacity: 0;
    transform: translateY(-4px);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-shortcuts__panel {
    animation: none;
  }
}
</style>

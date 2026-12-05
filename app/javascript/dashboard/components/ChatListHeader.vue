<script setup>
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { formatNumber } from '@chatwoot/utils';

import ConversationBasicFilter from './widgets/conversation/ConversationBasicFilter.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import FilterSelect from 'dashboard/components-next/filter/inputs/FilterSelect.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  pageTitle: { type: String, required: true },
  titleColor: { type: String, default: '' },
  searchScopeLabel: { type: String, default: '' },
  showStatusChips: { type: Boolean, default: false },
  hasAppliedFilters: { type: Boolean, required: true },
  hasActiveFolders: { type: Boolean, required: true },
  activeStatus: { type: String, required: true },
  isOnExpandedLayout: { type: Boolean, required: true },
  conversationStats: { type: Object, required: true },
  isListLoading: { type: Boolean, required: true },
  searchQuery: { type: String, default: '' },
  labelFilterOptions: { type: Array, default: () => [] },
  activeLabelFilter: { type: String, default: '' },
  activeLabelCount: { type: Number, default: null },
  showLabelFilter: { type: Boolean, default: false },
  showRottaShortcuts: { type: Boolean, default: false },
  isMarkingAllAsRead: { type: Boolean, default: false },
});

const emit = defineEmits([
  'addFolders',
  'deleteFolders',
  'resetFilters',
  'basicFilterChange',
  'filtersModal',
  'labelFilterChange',
  'updateSearchQuery',
  'markAllAsRead',
  'statusChange',
]);

const route = useRoute();
const router = useRouter();
const focusModeDialog = ref(null);

const rottaCopy = {
  markAllRead: 'Marcar tudo como lido',
  searchPlaceholder: 'Pesquisar conversas...',
  searchLabel: 'Pesquisar conversas',
  clearSearch: 'Limpar pesquisa',
  newConversation: 'Iniciar nova conversa',
  focusMode: 'Abrir modo focado de conversas',
  focusModeTitle: 'Abrir central focada de conversas?',
  focusModeDescription:
    'Uma nova janela será aberta sem a barra lateral, com layouts de uma a quatro conversas simultâneas. O Chatwoot atual continuará funcionando normalmente.',
  focusModeConfirm: 'Abrir central focada',
  cancel: 'Cancelar',
  showAll: 'Mostrar todas as conversas',
  statusGroup: 'Situação das conversas',
};

const searchPlaceholder = computed(() =>
  props.searchScopeLabel
    ? `Pesquisar em ${props.searchScopeLabel}...`
    : rottaCopy.searchPlaceholder
);

const searchScopeHint = computed(
  () => `Buscando só em ${props.searchScopeLabel}`
);

const STATUS_CHIPS = [
  { value: 'open', label: 'Abertas' },
  { value: 'pending', label: 'Pendentes' },
  { value: 'snoozed', label: 'Adiadas' },
  { value: 'resolved', label: 'Resolvidas' },
  { value: 'all', label: 'Todas' },
];

const activeLabelOption = computed(() =>
  props.labelFilterOptions.find(
    option => option.value && option.value === props.activeLabelFilter
  )
);

const labelFilterTriggerLabel = computed(() =>
  activeLabelOption.value ? activeLabelOption.value.label : 'Etiquetas'
);

const openFocusMode = () => focusModeDialog.value?.open();

const confirmFocusMode = () => {
  const target = router.resolve({
    name: 'conversation_focus_workspace',
    params: { accountId: route.params.accountId },
  });
  focusModeDialog.value?.close();
  window.open(target.href, '_blank', 'noopener,noreferrer');
};

const onBasicFilterChange = (value, type) => {
  emit('basicFilterChange', value, type);
};

const hasAppliedFiltersOrActiveFolders = computed(() => {
  return props.hasAppliedFilters || props.hasActiveFolders;
});

const allCount = computed(() => {
  if (props.activeLabelCount !== null) return props.activeLabelCount;
  return props.conversationStats?.allCount || 0;
});
const formattedAllCount = computed(() => formatNumber(allCount.value));
</script>

<template>
  <div
    class="flex flex-col gap-2 px-3 py-2"
    :class="{
      'border-b border-n-strong': hasAppliedFiltersOrActiveFolders,
    }"
  >
    <div
      class="flex items-center justify-between gap-2 min-w-0 rotta-chat-list-header"
    >
      <div class="flex items-center min-w-0 gap-1.5">
        <span
          v-if="titleColor"
          class="rotta-list-title-dot"
          :style="{ backgroundColor: titleColor }"
          aria-hidden="true"
        />
        <h1
          class="text-base font-semibold truncate text-n-slate-12"
          :title="pageTitle"
        >
          {{ pageTitle }}
        </h1>
        <span
          v-if="allCount > 0 && !isListLoading"
          class="rotta-list-count"
          :title="`${allCount} conversas`"
        >
          {{ formattedAllCount }}
        </span>
        <div
          v-if="showRottaShortcuts"
          class="flex items-center gap-1 ml-1 shrink-0"
        >
          <NextButton
            v-tooltip.top="rottaCopy.markAllRead"
            icon="i-lucide-mail-check"
            label="Ler tudo"
            slate
            xs
            faded
            :is-loading="isMarkingAllAsRead"
            @click="emit('markAllAsRead')"
          />
        </div>
      </div>
      <div class="flex items-center gap-1 shrink-0">
        <template v-if="hasAppliedFilters && !hasActiveFolders">
          <div class="relative">
            <NextButton
              v-tooltip.top-end="$t('FILTER.CUSTOM_VIEWS.ADD.SAVE_BUTTON')"
              icon="i-lucide-save"
              slate
              xs
              faded
              @click="emit('addFolders')"
            />
            <div
              id="saveFilterTeleportTarget"
              class="absolute z-50 mt-2"
              :class="{ 'ltr:right-0 rtl:left-0': isOnExpandedLayout }"
            />
          </div>
          <NextButton
            v-tooltip.top-end="$t('FILTER.CLEAR_BUTTON_LABEL')"
            icon="i-lucide-circle-x"
            ruby
            faded
            xs
            @click="emit('resetFilters')"
          />
        </template>
        <template v-if="hasActiveFolders">
          <div class="relative">
            <NextButton
              id="toggleConversationFilterButton"
              v-tooltip.top-end="$t('FILTER.CUSTOM_VIEWS.EDIT.EDIT_BUTTON')"
              icon="i-lucide-pen-line"
              slate
              xs
              faded
              @click="emit('filtersModal')"
            />
            <div
              id="conversationFilterTeleportTarget"
              class="absolute z-50 mt-2"
              :class="{ 'ltr:right-0 rtl:left-0': isOnExpandedLayout }"
            />
          </div>
          <NextButton
            id="toggleConversationFilterButton"
            v-tooltip.top-end="$t('FILTER.CUSTOM_VIEWS.DELETE.DELETE_BUTTON')"
            icon="i-lucide-trash-2"
            ruby
            xs
            faded
            @click="emit('deleteFolders')"
          />
        </template>
        <FilterSelect
          v-if="showLabelFilter"
          class="rotta-label-filter"
          :class="{ 'is-active': activeLabelOption }"
          :model-value="activeLabelFilter"
          :options="labelFilterOptions"
          :label="labelFilterTriggerLabel"
          @update:model-value="emit('labelFilterChange', $event)"
        />
        <button
          v-if="showLabelFilter && activeLabelOption"
          type="button"
          class="rotta-label-filter-clear"
          :aria-label="rottaCopy.showAll"
          :title="rottaCopy.showAll"
          @click="emit('labelFilterChange', '')"
        >
          <span class="i-lucide-x size-3.5" aria-hidden="true" />
        </button>
        <div v-if="!hasActiveFolders" class="relative">
          <NextButton
            id="toggleConversationFilterButton"
            v-tooltip.right="$t('FILTER.TOOLTIP_LABEL')"
            icon="i-lucide-list-filter"
            slate
            xs
            faded
            @click="emit('filtersModal')"
          />
          <div
            id="conversationFilterTeleportTarget"
            class="absolute z-50 mt-2"
            :class="{ 'ltr:right-0 rtl:left-0': isOnExpandedLayout }"
          />
        </div>
        <NextButton
          v-if="showRottaShortcuts"
          v-tooltip.top-end="rottaCopy.focusMode"
          icon="i-lucide-panels-top-left"
          orange
          xs
          :aria-label="rottaCopy.focusMode"
          @click="openFocusMode"
        />
        <slot name="basic-filter">
          <ConversationBasicFilter
            v-if="!hasAppliedFiltersOrActiveFolders"
            :is-on-expanded-layout="isOnExpandedLayout"
            @change-filter="onBasicFilterChange"
          />
        </slot>
      </div>
    </div>
    <div class="flex items-center gap-2">
      <div class="relative flex-1 min-w-0 rotta-conversation-search">
        <span
          v-if="!searchQuery"
          class="absolute top-1/2 ltr:right-2.5 rtl:left-2.5 flex size-4 -translate-y-1/2 items-center justify-center pointer-events-none i-lucide-search text-n-slate-10"
        />
        <input
          id="conversation-search"
          :value="searchQuery"
          type="search"
          autocomplete="off"
          :placeholder="searchPlaceholder"
          :aria-label="searchPlaceholder"
          class="rotta-search-input w-full h-9 ltr:pr-9 rtl:pl-9 ltr:pl-3 rtl:pr-3 rounded-xl text-sm text-n-slate-12 placeholder:text-n-slate-10"
          @input="emit('updateSearchQuery', $event.target.value)"
          @keydown.esc.prevent="emit('updateSearchQuery', '')"
        />
        <button
          v-if="searchQuery"
          type="button"
          class="absolute top-1/2 ltr:right-1.5 rtl:left-1.5 flex items-center justify-center size-6 -translate-y-1/2 rounded-lg text-n-slate-10 hover:bg-n-alpha-2 hover:text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          :aria-label="rottaCopy.clearSearch"
          :title="rottaCopy.clearSearch"
          @click="emit('updateSearchQuery', '')"
        >
          <span class="i-lucide-x size-3.5" aria-hidden="true" />
        </button>
      </div>
      <ComposeConversation align="start">
        <template #trigger="{ isOpen }">
          <NextButton
            v-tooltip.top="rottaCopy.newConversation"
            icon="i-lucide-plus"
            slate
            xs
            faded
            :class="{ '!bg-n-alpha-2 dark:!bg-n-slate-9/30': isOpen }"
            :aria-label="rottaCopy.newConversation"
          />
        </template>
      </ComposeConversation>
    </div>
    <div
      v-if="showStatusChips"
      class="rotta-status-chips"
      role="radiogroup"
      :aria-label="rottaCopy.statusGroup"
    >
      <button
        v-for="chip in STATUS_CHIPS"
        :key="chip.value"
        type="button"
        role="radio"
        class="rotta-status-chip"
        :class="{ 'is-active': activeStatus === chip.value }"
        :aria-checked="activeStatus === chip.value"
        @click="emit('statusChange', chip.value)"
      >
        {{ chip.label }}
      </button>
    </div>
    <p v-else-if="searchScopeLabel && searchQuery" class="rotta-search-scope">
      <span class="i-lucide-filter size-3" aria-hidden="true" />
      {{ searchScopeHint }}
    </p>
    <Dialog
      ref="focusModeDialog"
      type="edit"
      :title="rottaCopy.focusModeTitle"
      :description="rottaCopy.focusModeDescription"
      :confirm-button-label="rottaCopy.focusModeConfirm"
      :cancel-button-label="rottaCopy.cancel"
      @confirm="confirmFocusMode"
    />
  </div>
</template>

<style scoped>
.rotta-list-title-dot {
  flex-shrink: 0;
  width: 0.625rem;
  height: 0.625rem;
  border-radius: 999px;
  box-shadow: 0 0 0 3px rgb(var(--slate-3));
}

.rotta-list-count {
  flex-shrink: 0;
  padding: 0.125rem 0.5rem;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  @apply bg-n-slate-3 text-n-slate-11;
}

.rotta-search-input {
  margin: 0 !important;
  padding-block: 0 !important;
  padding-inline-start: 0.75rem !important;
  padding-inline-end: 2.25rem !important;
  border: 1px solid rgb(var(--slate-5)) !important;
  outline: none;
  @apply bg-n-solid-1;
  transition:
    border-color 120ms ease,
    box-shadow 120ms ease;
}

.rotta-search-input::-webkit-search-cancel-button {
  display: none;
}

.rotta-search-input:hover {
  border-color: rgb(var(--slate-7)) !important;
}

.rotta-search-input:focus {
  border-color: #2781f6 !important;
  box-shadow: 0 0 0 3px rgb(39 129 246 / 0.16);
}

.rotta-label-filter.is-active :deep(button) {
  outline: 1px solid rgb(var(--blue-7));
  @apply bg-n-blue-3 text-n-blue-11;
}

.rotta-label-filter-clear {
  display: grid;
  place-items: center;
  width: 1.5rem;
  height: 1.5rem;
  border-radius: 999px;
  @apply text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12;
}

.rotta-status-chips {
  display: flex;
  gap: 0.375rem;
  overflow-x: auto;
  scrollbar-width: none;
}

.rotta-status-chips::-webkit-scrollbar {
  display: none;
}

.rotta-status-chip {
  flex-shrink: 0;
  height: 1.75rem;
  padding: 0 0.75rem;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 500;
  border: 1px solid rgb(var(--slate-5));
  @apply text-n-slate-11 bg-n-solid-1;
  transition:
    background-color 120ms ease,
    color 120ms ease,
    border-color 120ms ease;
}

.rotta-status-chip:hover {
  border-color: rgb(var(--slate-7));
  @apply text-n-slate-12;
}

.rotta-status-chip.is-active {
  color: #fff;
  background: #2781f6;
  border-color: #2781f6;
}

.rotta-status-chip:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
}

.rotta-search-scope {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  margin: 0;
  font-size: 0.75rem;
  @apply text-n-blue-11;
}

/* Keep the clear affordance consistent across Chromium, Firefox, and Safari. */
:global(.rotta-conversation-search input::-webkit-search-cancel-button) {
  display: none;
  appearance: none;
}

@media (max-width: 479px) {
  .rotta-chat-list-header {
    align-items: flex-start;
    flex-wrap: wrap;
  }

  .rotta-chat-list-header > :first-child {
    flex: 1 1 100%;
    min-width: 0;
    overflow: hidden;
  }

  .rotta-chat-list-header > :last-child {
    flex: 0 0 100%;
    justify-content: flex-start;
  }
}
</style>

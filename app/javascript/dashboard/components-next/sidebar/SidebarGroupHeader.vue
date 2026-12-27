<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store.js';
import Icon from 'next/icon/Icon.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';

const props = defineProps({
  to: { type: [Object, String], default: '' },
  label: { type: String, default: '' },
  icon: { type: [String, Object], default: '' },
  expandable: { type: Boolean, default: false },
  isExpanded: { type: Boolean, default: false },
  isActive: { type: Boolean, default: false },
  hasActiveChild: { type: Boolean, default: false },
  getterKeys: { type: Object, default: () => ({}) },
  alertCount: { type: Number, default: 0 },
  badgeCount: { type: [Number, String], default: 0 },
});

const emit = defineEmits(['toggle']);

const showBadge = useMapGetter(props.getterKeys.badge);
const dynamicCount = useMapGetter(props.getterKeys.count);
const count = computed(() =>
  dynamicCount.value > 99 ? '99+' : dynamicCount.value
);
</script>

<template>
  <component
    :is="to ? 'router-link' : 'div'"
    class="rotta-nav-header flex items-center gap-2.5 px-2 rounded-[10px] h-[2.125rem] min-w-0"
    role="button"
    draggable="false"
    :to="to"
    :title="label"
    :aria-expanded="expandable ? isExpanded : undefined"
    :aria-current="isActive && !hasActiveChild ? 'page' : undefined"
    :class="{
      'has-fold': to && expandable,
      'is-active': isActive && !hasActiveChild,
      'text-n-slate-12 font-semibold': hasActiveChild,
      'text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12':
        !isActive && !hasActiveChild,
    }"
    @click.stop="emit('toggle')"
  >
    <div v-if="icon" class="relative flex items-center gap-2">
      <Icon v-if="icon" :icon="icon" class="size-4" />
      <span
        v-if="showBadge"
        class="size-2 -top-px ltr:-right-px rtl:-left-px bg-n-brand absolute rounded-full border border-n-solid-2"
      />
    </div>
    <div
      class="flex items-center gap-1.5 flex-grow justify-between min-w-0 flex-1"
    >
      <span
        class="truncate"
        :class="{
          'text-body-main': !isActive,
          'font-medium text-sm': isActive || hasActiveChild,
        }"
      >
        {{ label }}
      </span>
      <span
        v-if="alertCount > 0 && !expandable"
        class="inline-grid h-5 min-w-5 place-items-center rounded-full bg-n-ruby-9 px-1 text-xxs font-medium leading-3 text-white flex-shrink-0"
        data-test-id="sidebar-alert-count"
      >
        {{ alertCount > 99 ? '99+' : alertCount }}
      </span>
      <span
        v-else-if="dynamicCount && !expandable"
        class="inline-grid h-5 min-w-5 place-items-center rounded-full bg-n-slate-4 px-1 text-xxs font-medium leading-3 text-n-slate-12 dark:bg-n-slate-5 flex-shrink-0"
      >
        {{ count }}
      </span>
      <SidebarUnreadBadge v-else-if="badgeCount" :count="badgeCount" />
    </div>
    <span
      v-if="expandable && !to"
      class="i-lucide-chevron-down size-3.5 text-n-slate-10 transition-transform duration-150"
      :class="{ 'rotate-180': isExpanded }"
      aria-hidden="true"
    />
  </component>
</template>

<style scoped>
.rotta-nav-header {
  transition:
    background-color 120ms ease,
    color 120ms ease;
}

/* Room for the arrow, which is a button of its own (SidebarGroup) */
.rotta-nav-header.has-fold {
  padding-inline-end: 2.125rem;
}

.rotta-nav-header.has-fold :deep([data-test-id='sidebar-unread-badge']) {
  min-width: 1.5rem;
  padding: 0 0.4rem;
  font-size: 0.6875rem;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  background: rgb(255 255 255 / 0.72);
  box-shadow: 0 0 0 0.5px rgb(0 0 0 / 0.08);
}

.dark .rotta-nav-header.has-fold :deep([data-test-id='sidebar-unread-badge']) {
  background: rgb(255 255 255 / 0.1);
  box-shadow: none;
}

.rotta-nav-header.is-active :deep([data-test-id='sidebar-unread-badge']) {
  color: #fff !important;
  background: rgb(255 255 255 / 0.24) !important;
  box-shadow: none;
}

/* Item principal aberto igual aos itens de baixo: pílula terracota */
.rotta-nav-header.is-active {
  font-weight: 600;
  color: #fff;
  background-color: rgb(var(--blue-9));
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
}

.rotta-nav-header.is-active :deep(.size-4) {
  color: #fff;
}

.rotta-nav-header:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}
</style>

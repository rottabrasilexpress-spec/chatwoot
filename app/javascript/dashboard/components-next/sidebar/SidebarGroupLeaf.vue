<script setup>
import { isVNode, computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import Policy from 'dashboard/components/policy.vue';
import { useSidebarContext } from './provider';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';

const props = defineProps({
  label: { type: String, required: true },
  to: { type: [String, Object], required: true },
  icon: { type: [String, Object], default: null },
  active: { type: Boolean, default: false },
  component: { type: Function, default: null },
  badgeCount: { type: [Number, String], default: 0 },
  color: { type: String, default: '' },
  // Rotta: optional caption that opens a new block of items, and a tooltip.
  sectionLabel: { type: String, default: '' },
  description: { type: String, default: '' },
});

const { resolvePermissions, resolveFeatureFlag } = useSidebarContext();

const shouldRenderComponent = computed(() => {
  return typeof props.component === 'function' || isVNode(props.component);
});

const itemStyle = computed(() =>
  props.color ? { '--rotta-nav-color': props.color } : undefined
);
</script>

<template>
  <Policy
    :permissions="resolvePermissions(to)"
    :feature-flag="resolveFeatureFlag(to)"
    as="li"
    class="rotta-nav-leaf relative min-w-0 ps-3 py-px"
  >
    <p v-if="sectionLabel" class="rotta-nav-section">{{ sectionLabel }}</p>
    <component
      :is="to ? 'router-link' : 'div'"
      :to="to"
      :title="description || label"
      :style="itemStyle"
      :aria-current="active ? 'page' : undefined"
      class="rotta-nav-item group"
      :class="{ 'active is-active': active, 'has-color': color }"
    >
      <component
        :is="component"
        v-if="shouldRenderComponent"
        v-bind="{ label, icon, active, badgeCount }"
      />
      <template v-else>
        <span v-if="icon" class="rotta-nav-icon">
          <Icon
            :icon="icon"
            class="inline-block"
            :class="color ? 'size-[13px]' : 'size-[15px]'"
          />
        </span>
        <div class="flex-1 truncate min-w-0 rotta-nav-label">{{ label }}</div>
        <SidebarUnreadBadge :count="badgeCount" />
      </template>
    </component>
  </Policy>
</template>

<style scoped>
.rotta-nav-section {
  margin: 0.625rem 0 0.25rem;
  padding: 0 0.625rem;
  font-size: 0.6875rem;
  font-weight: 600;
  letter-spacing: 0.01em;
  @apply text-n-slate-10;
}

.rotta-nav-item {
  --rotta-nav-color: rgb(var(--slate-11));
  position: relative;
  display: flex;
  align-items: center;
  gap: 0.625rem;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem 0 0.375rem;
  border-radius: 10px;
  @apply text-n-slate-12;
  transition:
    background-color 120ms ease,
    box-shadow 120ms ease;
}

.rotta-nav-item:hover {
  @apply bg-n-alpha-2;
}

.rotta-nav-item:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rotta-nav-icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.5rem;
  height: 1.5rem;
  border-radius: 7px;
  color: var(--rotta-nav-color);
  background: color-mix(in srgb, var(--rotta-nav-color) 12%, transparent);
}

.rotta-nav-item:not(.has-color) .rotta-nav-icon {
  background: transparent;
}

.rotta-nav-label {
  font-size: 0.8125rem;
}

.rotta-nav-item.is-active {
  @apply bg-n-solid-1;
  box-shadow:
    0 1px 2px rgb(15 23 42 / 0.08),
    0 0 0 1px rgb(var(--slate-4));
}

.rotta-nav-item.is-active::before {
  content: '';
  position: absolute;
  inset-inline-start: -0.5rem;
  top: 0.45rem;
  bottom: 0.45rem;
  width: 3px;
  border-radius: 999px;
  background: var(--rotta-nav-color);
}

.rotta-nav-item.is-active:not(.has-color)::before {
  background: rgb(var(--brand));
}

.rotta-nav-item.is-active:not(.has-color) .rotta-nav-icon {
  color: rgb(var(--brand));
}

.rotta-nav-item.is-active .rotta-nav-label {
  font-weight: 600;
}

.rotta-nav-item :deep([data-test-id='sidebar-unread-badge']) {
  min-width: 1.5rem;
  height: 1.25rem;
  padding: 0 0.4rem;
  font-size: 0.6875rem;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  color: rgb(var(--slate-12));
  background: rgb(255 255 255 / 0.72);
  box-shadow: 0 0 0 0.5px rgb(0 0 0 / 0.08);
}

/* O número leva a cor da etapa, escurecida para ler bem no fundo areia */
.rotta-nav-item.has-color :deep([data-test-id='sidebar-unread-badge']) {
  color: color-mix(in srgb, var(--rotta-nav-color) 58%, #241a10);
}

.dark .rotta-nav-item :deep([data-test-id='sidebar-unread-badge']) {
  background: rgb(255 255 255 / 0.1);
  box-shadow: none;
}

.dark .rotta-nav-item.has-color :deep([data-test-id='sidebar-unread-badge']) {
  color: color-mix(in srgb, var(--rotta-nav-color) 55%, #ffffff);
}

/* No item aberto (terracota) o número fica branco */
.rotta-nav-item.is-active :deep([data-test-id='sidebar-unread-badge']),
.rotta-nav-item.active :deep([data-test-id='sidebar-unread-badge']) {
  color: #fff !important;
  background: rgb(255 255 255 / 0.24) !important;
  box-shadow: none;
}
</style>

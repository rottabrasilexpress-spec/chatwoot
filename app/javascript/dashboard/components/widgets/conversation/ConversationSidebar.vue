<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import ContactPanel from 'dashboard/routes/dashboard/conversation/ContactPanel.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useWindowSize } from '@vueuse/core';
import { vOnClickOutside } from '@vueuse/components';

defineProps({
  currentChat: {
    required: true,
    type: Object,
  },
});

const { uiSettings, updateUISettings } = useUISettings();
const { width: windowWidth } = useWindowSize();

const activeTab = computed(() => {
  const { is_contact_sidebar_open: isContactSidebarOpen } = uiSettings.value;

  if (isContactSidebarOpen) {
    return 0;
  }
  return null;
});

const isNarrowScreen = computed(() => windowWidth.value <= 1180);

// The contact opens as a large window by default, like a macOS inspector
// window. From the window it can be pinned to the side, and from the side
// panel it can go back to the window. The choice is kept per agent.
const contactMode = computed(() =>
  uiSettings.value.rotta_contact_mode === 'side' ? 'side' : 'window'
);
const isWindow = computed(
  () => contactMode.value === 'window' && activeTab.value === 0
);
const setContactMode = mode => updateUISettings({ rotta_contact_mode: mode });
const windowRef = ref(null);
let lastFocus = null;
watch(isWindow, async open => {
  if (open) {
    lastFocus = document.activeElement;
    await nextTick();
    windowRef.value?.focus({ preventScroll: true });
  } else if (lastFocus?.isConnected) {
    lastFocus.focus({ preventScroll: true });
    lastFocus = null;
  }
});

// Wide screens: drag the panel's inner edge to make it wider or narrower,
// like a macOS inspector. Double-click returns to the default width.
const { t } = useI18n();
const WIDTH_KEY = 'rotta.contactPanelWidth';
const MIN_WIDTH = 300;
const panelWidth = ref(0);
const resizing = ref(false);
let dragStart = null;
const maxWidth = () =>
  Math.max(MIN_WIDTH, Math.min(640, Math.round(windowWidth.value * 0.45)));
const clampWidth = value =>
  Math.min(maxWidth(), Math.max(MIN_WIDTH, Math.round(value)));
const saveWidth = value => {
  try {
    if (value) localStorage.setItem(WIDTH_KEY, String(value));
    else localStorage.removeItem(WIDTH_KEY);
  } catch (error) {
    // Private mode: the width lasts until the page reloads.
  }
};
onMounted(() => {
  try {
    const saved = Number(localStorage.getItem(WIDTH_KEY)) || 0;
    if (saved) panelWidth.value = clampWidth(saved);
  } catch (error) {
    panelWidth.value = 0;
  }
});
const isRtl = () => document.documentElement.dir === 'rtl';
const onResizeStart = event => {
  if (event.button !== 0) return;
  event.preventDefault();
  const panel = event.currentTarget.parentElement;
  dragStart = { x: event.clientX, width: panel.getBoundingClientRect().width };
  resizing.value = true;
  event.currentTarget.setPointerCapture?.(event.pointerId);
};
const onResizeMove = event => {
  if (!dragStart) return;
  const delta = isRtl()
    ? event.clientX - dragStart.x
    : dragStart.x - event.clientX;
  panelWidth.value = clampWidth(dragStart.width + delta);
};
const onResizeEnd = () => {
  if (!dragStart) return;
  dragStart = null;
  resizing.value = false;
  saveWidth(panelWidth.value);
};
const resetWidth = () => {
  panelWidth.value = 0;
  saveWidth(0);
};
const onResizeKey = event => {
  const step = { ArrowLeft: 24, ArrowRight: -24 }[event.key];
  if (!step) return;
  event.preventDefault();
  const current = panelWidth.value || 340;
  panelWidth.value = clampWidth(current + (isRtl() ? -step : step));
  saveWidth(panelWidth.value);
};
const closeContactWindow = () =>
  updateUISettings({
    is_contact_sidebar_open: false,
    is_copilot_panel_open: false,
  });
// Esc closes the window unless another dialog or menu above it is open.
const onWindowKey = event => {
  if (event.key !== 'Escape' || !isWindow.value || event.defaultPrevented)
    return;
  const above = document.querySelector(
    'dialog[open], .modal-mask, [data-popover-content], .ProseMirror-prompt'
  );
  if (above && !windowRef.value?.contains(above)) return;
  const tag = event.target?.tagName;
  if (tag === 'INPUT' || tag === 'TEXTAREA' || event.target?.isContentEditable)
    return;
  event.preventDefault();
  closeContactWindow();
};
// Capture phase: runs before a menu or popover above the window closes itself.
onMounted(() => window.addEventListener('keydown', onWindowKey, true));
onBeforeUnmount(() => window.removeEventListener('keydown', onWindowKey, true));

const panelStyle = computed(() =>
  panelWidth.value && !isNarrowScreen.value
    ? { '--rotta-contact-width': `${panelWidth.value}px` }
    : undefined
);

const closeContactPanel = () => {
  if (isNarrowScreen.value && uiSettings.value?.is_contact_sidebar_open) {
    updateUISettings({
      is_contact_sidebar_open: false,
      is_copilot_panel_open: false,
    });
  }
};
</script>

<template>
  <Teleport v-if="contactMode === 'window'" to="body">
    <Transition name="rotta-contact-window">
      <div
        v-if="isWindow"
        class="rotta-contact-window-backdrop"
        @mousedown.self="closeContactWindow"
      >
        <section
          ref="windowRef"
          class="rotta-contact-window"
          role="dialog"
          aria-modal="true"
          :aria-label="t('CONVERSATION.SIDEBAR.PROFILE_TITLE')"
          tabindex="-1"
        >
          <header class="rotta-contact-window__bar">
            <div class="rotta-contact-window__lights">
              <button
                type="button"
                class="rotta-light rotta-light--close"
                :aria-label="t('CONVERSATION.SIDEBAR.WINDOW_CLOSE')"
                :title="t('CONVERSATION.SIDEBAR.WINDOW_CLOSE')"
                @click="closeContactWindow"
              >
                <span class="i-lucide-x" aria-hidden="true" />
              </button>
            </div>
            <p class="rotta-contact-window__title">
              {{ t('CONVERSATION.SIDEBAR.PROFILE_TITLE') }}
            </p>
            <button
              type="button"
              class="rotta-contact-window__pin"
              :title="t('CONVERSATION.SIDEBAR.PIN_SIDE_HINT')"
              @click="setContactMode('side')"
            >
              <span class="i-lucide-panel-right size-4" aria-hidden="true" />
              {{ t('CONVERSATION.SIDEBAR.PIN_SIDE') }}
            </button>
          </header>
          <div class="rotta-contact-window__body">
            <ContactPanel
              layout="window"
              :conversation-id="currentChat.id"
              :inbox-id="currentChat.inbox_id"
            />
          </div>
        </section>
      </div>
    </Transition>
  </Teleport>
  <div
    v-else
    v-on-click-outside="[
      () => closeContactPanel(),
      {
        ignore: [
          'dialog.ProseMirror-prompt-backdrop',
          '[data-popover-content]',
          '[data-popover-backdrop]',
        ],
      },
    ]"
    class="rotta-conversation-sidebar bg-n-surface-2 h-full overflow-hidden flex flex-col fixed top-0 z-40 w-full max-w-sm transition-transform duration-300 ease-in-out ltr:right-0 rtl:left-0 md:relative md:w-[320px] md:min-w-[320px] ltr:border-l rtl:border-r border-n-weak 2xl:min-w-[360px] 2xl:w-[360px] shadow-lg md:shadow-none"
    :class="[
      {
        'md:flex': activeTab === 0,
        'md:hidden': activeTab !== 0,
        'is-sized': panelStyle,
        'is-resizing': resizing,
      },
    ]"
    :style="panelStyle"
  >
    <div
      v-if="!isNarrowScreen"
      class="rotta-panel-resizer"
      role="separator"
      aria-orientation="vertical"
      tabindex="0"
      :aria-label="t('CONVERSATION.SIDEBAR.RESIZE')"
      :title="t('CONVERSATION.SIDEBAR.RESIZE_HINT')"
      @pointerdown="onResizeStart"
      @pointermove="onResizeMove"
      @pointerup="onResizeEnd"
      @pointercancel="onResizeEnd"
      @dblclick="resetWidth"
      @keydown="onResizeKey"
    />
    <div class="flex flex-1 overflow-auto">
      <ContactPanel
        v-show="activeTab === 0"
        layout="side"
        :conversation-id="currentChat.id"
        :inbox-id="currentChat.inbox_id"
      />
    </div>
  </div>
</template>

<style scoped>
.rotta-contact-window-backdrop {
  position: fixed;
  inset: 0;
  z-index: 60;
  display: grid;
  place-items: center;
  padding: 1.5rem;
  background: rgb(var(--slate-12) / 0.18);
  backdrop-filter: blur(6px) saturate(120%);
}

.rotta-contact-window {
  display: flex;
  flex-direction: column;
  width: min(1040px, 100%);
  height: min(840px, calc(100vh - 3rem));
  overflow: hidden;
  background: var(--rotta-contact-panel-bg, rgb(var(--solid-2)));
  border-radius: 1.25rem;
  outline: none;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 30px 80px rgb(0 0 0 / 0.28),
    0 8px 24px rgb(0 0 0 / 0.12);
}

.rotta-contact-window__bar {
  position: relative;
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.75rem;
  height: 3.25rem;
  padding: 0 1rem;
  border-bottom: 1px solid rgb(var(--slate-12) / 0.08);
}

.rotta-contact-window__lights {
  display: flex;
  gap: 0.5rem;
}

.rotta-light {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: center;
  width: 1.5rem;
  height: 1.5rem;
  padding: 0;
  margin: 0;
  line-height: 0;
  font-size: 0.875rem;
  color: rgb(255 255 255);
  background: #e0574f;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(0 0 0 / 0.12);
}

.rotta-light > span {
  display: block;
  width: 0.8125rem;
  height: 0.8125rem;
  margin: 0;
}

.rotta-contact-window__title {
  position: absolute;
  inset-inline: 0;
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  text-align: center;
  pointer-events: none;
}

.rotta-contact-window__pin {
  position: relative;
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  height: 2rem;
  padding: 0 0.875rem;
  margin-inline-start: auto;
  font-size: 0.8125rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.12);
  transition: background-color 150ms ease;
}

.rotta-contact-window__pin:hover {
  background: rgb(var(--slate-3));
}

.rotta-contact-window__body {
  flex: 1 1 auto;
  min-height: 0;
  overflow-y: auto;
  overscroll-behavior: contain;
}

.rotta-contact-window-enter-active,
.rotta-contact-window-leave-active {
  transition: opacity 200ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-contact-window-enter-active .rotta-contact-window,
.rotta-contact-window-leave-active .rotta-contact-window {
  transition: transform 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-contact-window-enter-from,
.rotta-contact-window-leave-to {
  opacity: 0;
}

.rotta-contact-window-enter-from .rotta-contact-window,
.rotta-contact-window-leave-to .rotta-contact-window {
  transform: scale(0.97);
}

@media (max-width: 720px) {
  .rotta-contact-window-backdrop {
    padding: 0;
  }

  /* No room for a side panel on a phone, and the button covered the title. */
  .rotta-contact-window__pin {
    display: none;
  }

  .rotta-contact-window {
    width: 100%;
    height: 100%;
    border-radius: 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-contact-window-enter-active .rotta-contact-window,
  .rotta-contact-window-leave-active .rotta-contact-window {
    transition: none;
  }
}

@media (min-width: 1181px) {
  .rotta-conversation-sidebar.is-sized {
    width: var(--rotta-contact-width) !important;
    min-width: var(--rotta-contact-width) !important;
    max-width: none !important;
  }
}

.rotta-conversation-sidebar.is-resizing {
  transition: none;
  user-select: none;
}

.rotta-panel-resizer {
  position: absolute;
  inset-block: 0;
  inset-inline-start: -3px;
  z-index: 5;
  width: 7px;
  cursor: ew-resize;
  touch-action: none;
}

.rotta-panel-resizer::after {
  position: absolute;
  inset-block: 0;
  inset-inline-start: 3px;
  width: 1px;
  content: '';
  background: transparent;
  transition: background-color 150ms ease;
}

.rotta-panel-resizer:hover::after,
.is-resizing .rotta-panel-resizer::after,
.rotta-panel-resizer:focus-visible::after {
  width: 2px;
  background: var(--mac-focus, rgb(var(--brand)));
}

.rotta-panel-resizer:focus-visible {
  outline: none;
}

@media (max-width: 1180px) {
  .rotta-conversation-sidebar {
    position: fixed !important;
    inset-block: 0;
    width: min(360px, calc(100vw - 1.5rem)) !important;
    min-width: 0 !important;
    max-width: 360px !important;
    box-shadow: 0 1rem 3rem rgb(0 0 0 / 28%);
  }
}
</style>

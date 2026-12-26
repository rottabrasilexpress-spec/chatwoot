<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  provide,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import ContactPanel from 'dashboard/routes/dashboard/conversation/ContactPanel.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { PROFILE_WINDOW } from 'dashboard/composables/useFloatingWindow';
import { useWindowSize } from '@vueuse/core';
import { vOnClickOutside } from '@vueuse/components';

const props = defineProps({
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
// Below this the panel covers the conversation; from here up they fit side by
// side, because the list has already left the screen.
const isOverlay = computed(() => windowWidth.value < 960);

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

// 18/12 (Kelvin): the profile is a real macOS window: drag it by the title
// bar, resize it by any edge or corner, minimize it to a pill, fill the
// screen, and "Usar o chat por trás" leaves the conversation usable behind it.
const FRAME_KEY = PROFILE_WINDOW.storageKey;
const PASS_KEY = 'rotta.contactWindowPassthrough';
const MIN_W = 560;
const MIN_H = 420;
const EDGE = 12;
const frame = ref({ x: 0, y: 0, w: 0, h: 0 });
const maximized = ref(false);
const minimized = ref(false);
const passthrough = ref(false);
const moving = ref(false);
let gesture = null;
const viewport = () => ({ w: window.innerWidth, h: window.innerHeight });
const clampFrame = value => {
  const { w, h } = viewport();
  const width = Math.min(Math.max(value.w, MIN_W), w - EDGE * 2);
  const height = Math.min(Math.max(value.h, MIN_H), h - EDGE * 2);
  return {
    w: width,
    h: height,
    x: Math.min(Math.max(value.x, EDGE), w - width - EDGE),
    y: Math.min(Math.max(value.y, EDGE), h - height - EDGE),
  };
};
const defaultFrame = () => {
  const { w, h } = viewport();
  const width = Math.min(PROFILE_WINDOW.width, w - EDGE * 2);
  const height = Math.min(PROFILE_WINDOW.height, h - EDGE * 2);
  return clampFrame({
    w: width,
    h: height,
    x: Math.round((w - width) / 2),
    y: Math.round((h - height) / 2),
  });
};
const readStored = (key, fallback) => {
  try {
    const value = localStorage.getItem(key);
    return value ? JSON.parse(value) : fallback;
  } catch (error) {
    return fallback;
  }
};
const store = (key, value) => {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch (error) {
    // Private mode: the choice lasts until the page reloads.
  }
};
onMounted(() => {
  const saved = readStored(FRAME_KEY, null);
  frame.value = saved?.w ? clampFrame(saved) : defaultFrame();
  passthrough.value = Boolean(readStored(PASS_KEY, false));
});
watch(isWindow, open => {
  if (open) minimized.value = false;
});
const isSmallWindow = computed(() => windowWidth.value < 720);
const windowStyle = computed(() =>
  maximized.value || isSmallWindow.value || !frame.value.w
    ? undefined
    : {
        left: `${frame.value.x}px`,
        top: `${frame.value.y}px`,
        width: `${frame.value.w}px`,
        height: `${frame.value.h}px`,
      }
);
const HANDLES = ['n', 's', 'e', 'w', 'ne', 'nw', 'se', 'sw'];
function onGestureMove(event) {
  if (!gesture) return;
  const dx = event.clientX - gesture.x;
  const dy = event.clientY - gesture.y;
  const start = gesture.frame;
  const next = { ...start };
  if (gesture.kind === 'move') {
    next.x = start.x + dx;
    next.y = start.y + dy;
  } else {
    const edge = gesture.kind;
    if (edge.includes('e')) next.w = start.w + dx;
    if (edge.includes('s')) next.h = start.h + dy;
    if (edge.includes('w')) {
      next.w = Math.max(MIN_W, start.w - dx);
      next.x = start.x + start.w - next.w;
    }
    if (edge.includes('n')) {
      next.h = Math.max(MIN_H, start.h - dy);
      next.y = start.y + start.h - next.h;
    }
  }
  frame.value = clampFrame(next);
}
function stopGesture() {
  if (!gesture) return;
  gesture = null;
  moving.value = false;
  window.removeEventListener('pointermove', onGestureMove);
  window.removeEventListener('pointerup', stopGesture);
  window.removeEventListener('pointercancel', stopGesture);
  store(FRAME_KEY, frame.value);
}
const startGesture = (kind, event) => {
  if (event.button !== 0 || maximized.value || isSmallWindow.value) return;
  if (kind === 'move' && event.target.closest('button, a, input')) return;
  event.preventDefault();
  gesture = {
    kind,
    x: event.clientX,
    y: event.clientY,
    frame: { ...frame.value },
  };
  moving.value = true;
  window.addEventListener('pointermove', onGestureMove);
  window.addEventListener('pointerup', stopGesture);
  window.addEventListener('pointercancel', stopGesture);
};
const toggleMaximize = () => {
  maximized.value = !maximized.value;
};
const minimizeWindow = () => {
  minimized.value = true;
};
const restoreWindow = () => {
  minimized.value = false;
};
const togglePassthrough = () => {
  passthrough.value = !passthrough.value;
  store(PASS_KEY, passthrough.value);
};
// Like a macOS window, a click outside a floating window does not close it
// (the edges are thin and a near miss would lose the window). The small
// screen sheet and the old centered window still close on an outside click.
const onBackdropDown = () => {
  if (!passthrough.value && !windowStyle.value) closeContactWindow();
};
const contactName = computed(() => props.currentChat?.meta?.sender?.name || '');
const onViewportResize = () => {
  if (frame.value.w) frame.value = clampFrame(frame.value);
};
onMounted(() => window.addEventListener('resize', onViewportResize));
onBeforeUnmount(() => {
  stopGesture();
  window.removeEventListener('resize', onViewportResize);
});
// Esc closes the window unless another dialog or menu above it is open.
const onWindowKey = event => {
  if (event.key !== 'Escape' || !isWindow.value || event.defaultPrevented)
    return;
  if (minimized.value) return;
  // A window opened over the profile, like the driver's, closes only itself.
  if (event.target?.closest?.('.rw')) return;
  if (passthrough.value && !windowRef.value?.contains(document.activeElement))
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
  if (isOverlay.value && uiSettings.value?.is_contact_sidebar_open) {
    updateUISettings({
      is_contact_sidebar_open: false,
      is_copilot_panel_open: false,
    });
  }
};

// Something in the profile points at a message: the window goes to its pill
// (or the narrow side panel closes), so the conversation can be read.
provide('rottaShowConversation', () => {
  if (contactMode.value === 'window') minimizeWindow();
  else closeContactPanel();
});
</script>

<template>
  <Teleport v-if="contactMode === 'window'" to="body">
    <Transition name="rotta-contact-window">
      <div
        v-if="isWindow"
        v-show="!minimized"
        class="rotta-contact-window-backdrop"
        :class="{ 'is-passthrough': passthrough, 'is-free': !!windowStyle }"
        @mousedown.self="onBackdropDown"
      >
        <section
          ref="windowRef"
          class="rotta-contact-window"
          :class="{
            'is-maximized': maximized && !isSmallWindow,
            'is-moving': moving,
            'is-floating': !!windowStyle,
          }"
          :style="windowStyle"
          role="dialog"
          :aria-modal="passthrough ? 'false' : 'true'"
          :aria-label="t('CONVERSATION.SIDEBAR.PROFILE_TITLE')"
          tabindex="-1"
        >
          <header
            class="rotta-contact-window__bar"
            @pointerdown="startGesture('move', $event)"
            @dblclick="toggleMaximize"
          >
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
              <button
                type="button"
                class="rotta-light rotta-light--min"
                :aria-label="t('CONVERSATION.SIDEBAR.WINDOW_MINIMIZE')"
                :title="t('CONVERSATION.SIDEBAR.WINDOW_MINIMIZE')"
                @click="minimizeWindow"
              >
                <span class="i-lucide-minus" aria-hidden="true" />
              </button>
              <button
                type="button"
                class="rotta-light rotta-light--max"
                :aria-label="
                  maximized
                    ? t('CONVERSATION.SIDEBAR.WINDOW_RESTORE')
                    : t('CONVERSATION.SIDEBAR.WINDOW_MAXIMIZE')
                "
                :title="
                  maximized
                    ? t('CONVERSATION.SIDEBAR.WINDOW_RESTORE')
                    : t('CONVERSATION.SIDEBAR.WINDOW_MAXIMIZE')
                "
                @click="toggleMaximize"
              >
                <span
                  :class="
                    maximized ? 'i-lucide-minimize-2' : 'i-lucide-maximize-2'
                  "
                  aria-hidden="true"
                />
              </button>
            </div>
            <p class="rotta-contact-window__title">
              {{ t('CONVERSATION.SIDEBAR.PROFILE_TITLE') }}
            </p>
            <button
              type="button"
              class="rotta-contact-window__pin rotta-contact-window__pass"
              :class="{ 'is-on': passthrough }"
              :aria-pressed="passthrough"
              :title="t('CONVERSATION.SIDEBAR.PASSTHROUGH_HINT')"
              @click="togglePassthrough"
            >
              <span
                :class="
                  passthrough
                    ? 'i-lucide-mouse-pointer-click'
                    : 'i-lucide-layers'
                "
                class="size-4"
                aria-hidden="true"
              />
              {{
                passthrough
                  ? t('CONVERSATION.SIDEBAR.PASSTHROUGH_ON')
                  : t('CONVERSATION.SIDEBAR.PASSTHROUGH')
              }}
            </button>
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
          <template v-if="windowStyle">
            <span
              v-for="handle in HANDLES"
              :key="handle"
              class="rotta-contact-window__edge"
              :class="`is-${handle}`"
              :title="t('CONVERSATION.SIDEBAR.RESIZE_EDGE')"
              aria-hidden="true"
              @pointerdown="startGesture(handle, $event)"
            />
          </template>
        </section>
      </div>
    </Transition>
    <button
      v-if="isWindow && minimized"
      type="button"
      class="rotta-contact-pill"
      :title="t('CONVERSATION.SIDEBAR.WINDOW_PILL', { name: contactName })"
      @click="restoreWindow"
    >
      <span class="rotta-contact-pill__icon" aria-hidden="true">
        <span class="i-lucide-user-round size-4" />
      </span>
      <span class="rotta-contact-pill__text">
        {{ t('CONVERSATION.SIDEBAR.WINDOW_PILL', { name: contactName }) }}
      </span>
      <span
        class="rotta-contact-pill__close"
        role="button"
        tabindex="0"
        :aria-label="t('CONVERSATION.SIDEBAR.WINDOW_CLOSE')"
        @click.stop="closeContactWindow"
        @keydown.enter.stop.prevent="closeContactWindow"
      >
        <span class="i-lucide-x size-3.5" aria-hidden="true" />
      </span>
    </button>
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
          '.rw',
          '.rw-pill',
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

.rotta-contact-window-backdrop.is-free {
  display: block;
}

/* "Usar o chat por trás": no veil, clicks go to the conversation. */
.rotta-contact-window-backdrop.is-passthrough {
  pointer-events: none;
  background: transparent;
  backdrop-filter: none;
}

.rotta-contact-window-backdrop.is-passthrough .rotta-contact-window {
  pointer-events: auto;
}

.rotta-contact-window.is-floating {
  position: fixed;
}

.rotta-contact-window {
  container-type: inline-size;
}

/* A narrow window has no room for the centered title and both buttons. */
@container (max-width: 820px) {
  .rotta-contact-window__title {
    display: none;
  }
}

@container (max-width: 560px) {
  .rotta-contact-window__pin:not(.rotta-contact-window__pass) {
    display: none;
  }
}

.rotta-contact-window.is-maximized {
  position: fixed;
  inset: 0.75rem;
  width: auto;
  height: auto;
}

.rotta-contact-window.is-moving {
  user-select: none;
}

.rotta-contact-window__bar {
  cursor: grab;
  touch-action: none;
}

.is-moving .rotta-contact-window__bar {
  cursor: grabbing;
}

.rotta-contact-window__bar button {
  cursor: default;
}

.rotta-light--min {
  color: rgb(0 0 0 / 0.55) !important;
  background: #e7b33f !important;
}

.rotta-light--max {
  color: rgb(0 0 0 / 0.55) !important;
  background: #5ab55a !important;
}

.rotta-contact-window__lights .rotta-light > span {
  opacity: 0;
  transition: opacity 120ms ease;
}

.rotta-contact-window__lights:hover .rotta-light > span,
.rotta-contact-window__lights .rotta-light:focus-visible > span {
  opacity: 1;
}

.rotta-contact-window__pass {
  margin-inline-start: auto;
}

.rotta-contact-window__pass + .rotta-contact-window__pin {
  margin-inline-start: 0.5rem;
}

.rotta-contact-window__pass.is-on {
  color: #fff;
  background: #3a6ea5;
  box-shadow: none;
}

.rotta-contact-window__pass.is-on:hover {
  background: #335f8f;
}

.rotta-contact-window__edge {
  position: absolute;
  z-index: 20;
  touch-action: none;
}

.rotta-contact-window__edge.is-n,
.rotta-contact-window__edge.is-s {
  inset-inline: 14px;
  height: 7px;
  cursor: ns-resize;
}

.rotta-contact-window__edge.is-n {
  top: -3px;
}

.rotta-contact-window__edge.is-s {
  bottom: -3px;
}

.rotta-contact-window__edge.is-e,
.rotta-contact-window__edge.is-w {
  inset-block: 14px;
  width: 7px;
  cursor: ew-resize;
}

.rotta-contact-window__edge.is-e {
  right: -3px;
}

.rotta-contact-window__edge.is-w {
  left: -3px;
}

/* Corners sit inside the rounded edge, or the clip would hide them. */
.rotta-contact-window__edge.is-ne,
.rotta-contact-window__edge.is-nw,
.rotta-contact-window__edge.is-se,
.rotta-contact-window__edge.is-sw {
  width: 18px;
  height: 18px;
}

.rotta-contact-window__edge.is-ne {
  top: 0;
  right: 0;
  cursor: nesw-resize;
}

.rotta-contact-window__edge.is-sw {
  bottom: 0;
  left: 0;
  cursor: nesw-resize;
}

.rotta-contact-window__edge.is-nw {
  top: 0;
  left: 0;
  cursor: nwse-resize;
}

.rotta-contact-window__edge.is-se {
  right: 0;
  bottom: 0;
  cursor: nwse-resize;
}

.rotta-contact-pill {
  position: fixed;
  right: 1.25rem;
  bottom: 4.5rem;
  z-index: 70;
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  max-width: min(24rem, calc(100vw - 2.5rem));
  height: 2.75rem;
  padding: 0 0.5rem 0 0.375rem;
  font-size: 0.8125rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 12px 30px rgb(0 0 0 / 0.2);
}

.rotta-contact-pill__icon {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #fff;
  background: var(--rotta-accent, #b5643c);
  border-radius: 999px;
}

.rotta-contact-pill__text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-contact-pill__close {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  place-items: center;
  color: rgb(var(--slate-11));
  border-radius: 999px;
}

.rotta-contact-pill__close:hover {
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

@media (max-width: 959px) {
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

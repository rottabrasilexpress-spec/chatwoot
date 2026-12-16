<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, reactive, ref } from 'vue';
import RouteMapView from './RouteMapView.vue';
import { closeRouteMap, routeMapWindow } from 'dashboard/helper/rottaRouteMap';

// A floating macOS-style window with the route map: drag it by the title
// bar, resize it by the corner, minimize it to a pill or fill the screen.
// The conversation underneath stays usable, like a second app window.
const MIN_W = 420;
const MIN_H = 360;
const MARGIN = 12;

const frame = reactive({ x: 0, y: 0, w: 0, h: 0 });
const maximized = ref(false);
const dragging = ref(false);
let gesture = null;

const viewport = () => ({ w: window.innerWidth, h: window.innerHeight });
const clampFrame = () => {
  const { w, h } = viewport();
  frame.w = Math.min(Math.max(frame.w, MIN_W), w - MARGIN * 2);
  frame.h = Math.min(Math.max(frame.h, MIN_H), h - MARGIN * 2);
  frame.x = Math.min(Math.max(frame.x, MARGIN), w - frame.w - MARGIN);
  frame.y = Math.min(Math.max(frame.y, MARGIN), h - frame.h - MARGIN);
};
const centerFrame = () => {
  const { w, h } = viewport();
  frame.w = Math.min(960, w - MARGIN * 2);
  frame.h = Math.min(680, h - MARGIN * 2);
  frame.x = Math.round((w - frame.w) / 2);
  frame.y = Math.round((h - frame.h) / 2);
  clampFrame();
};
centerFrame();

const isSmallScreen = computed(() => window.innerWidth < 720);
const windowStyle = computed(() =>
  maximized.value || isSmallScreen.value
    ? undefined
    : {
        left: `${frame.x}px`,
        top: `${frame.y}px`,
        width: `${frame.w}px`,
        height: `${frame.h}px`,
      }
);

const title = computed(() => {
  if (routeMapWindow.title) return routeMapWindow.title;
  return routeMapWindow.origin && routeMapWindow.destination
    ? 'Rota da mudança'
    : 'Endereço no mapa';
});
const pillText = computed(() =>
  [routeMapWindow.origin, routeMapWindow.destination]
    .filter(Boolean)
    .map(text => text.split(',').slice(-2).join(',').trim() || text)
    .join(' → ')
);

const stopGesture = () => {
  gesture = null;
  dragging.value = false;
  window.removeEventListener('pointermove', onPointerMove);
  window.removeEventListener('pointerup', stopGesture);
  window.removeEventListener('pointercancel', stopGesture);
};

function onPointerMove(event) {
  if (!gesture) return;
  const dx = event.clientX - gesture.x;
  const dy = event.clientY - gesture.y;
  if (gesture.kind === 'move') {
    frame.x = gesture.frame.x + dx;
    frame.y = gesture.frame.y + dy;
  } else {
    frame.w = gesture.frame.w + dx;
    frame.h = gesture.frame.h + dy;
  }
  clampFrame();
}

const startGesture = (kind, event) => {
  if (event.button !== 0 || maximized.value || isSmallScreen.value) return;
  if (kind === 'move' && event.target.closest('button, a')) return;
  event.preventDefault();
  gesture = {
    kind,
    x: event.clientX,
    y: event.clientY,
    frame: { ...frame },
  };
  dragging.value = true;
  window.addEventListener('pointermove', onPointerMove);
  window.addEventListener('pointerup', stopGesture);
  window.addEventListener('pointercancel', stopGesture);
};

const toggleMaximize = () => {
  maximized.value = !maximized.value;
};
const minimize = () => {
  routeMapWindow.minimized = true;
};
const restore = () => {
  routeMapWindow.minimized = false;
};

const onResize = () => clampFrame();
window.addEventListener('resize', onResize);
onBeforeUnmount(() => {
  stopGesture();
  window.removeEventListener('resize', onResize);
});
</script>

<template>
  <Teleport to="body">
    <Transition name="rotta-map-window">
      <section
        v-show="!routeMapWindow.minimized"
        class="rotta-map-window"
        :class="{
          'is-maximized': maximized || isSmallScreen,
          'is-dragging': dragging,
        }"
        :style="windowStyle"
        role="dialog"
        :aria-label="title"
      >
        <header
          class="rotta-map-window__bar"
          @pointerdown="startGesture('move', $event)"
          @dblclick="toggleMaximize"
        >
          <div class="rotta-map-window__lights">
            <button
              type="button"
              class="rotta-map-light is-close"
              aria-label="Fechar mapa"
              title="Fechar"
              @click="closeRouteMap"
            >
              <span class="i-lucide-x" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="rotta-map-light is-min"
              aria-label="Minimizar mapa"
              title="Minimizar"
              @click="minimize"
            >
              <span class="i-lucide-minus" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="rotta-map-light is-max"
              :aria-label="maximized ? 'Restaurar tamanho' : 'Maximizar mapa'"
              :title="maximized ? 'Restaurar' : 'Maximizar'"
              @click="toggleMaximize"
            >
              <span
                :class="maximized ? 'i-lucide-minimize-2' : 'i-lucide-maximize-2'"
                aria-hidden="true"
              />
            </button>
          </div>
          <p class="rotta-map-window__title">
            <span class="i-lucide-map size-4" aria-hidden="true" />
            {{ title }}
          </p>
        </header>
        <div class="rotta-map-window__body">
          <RouteMapView
            :origin="routeMapWindow.origin"
            :destination="routeMapWindow.destination"
          />
        </div>
        <div
          v-if="!maximized && !isSmallScreen"
          class="rotta-map-window__grip"
          title="Arraste para mudar o tamanho"
          @pointerdown="startGesture('resize', $event)"
        />
      </section>
    </Transition>
    <button
      v-if="routeMapWindow.minimized"
      type="button"
      class="rotta-map-pill"
      title="Voltar ao mapa"
      @click="restore"
    >
      <span class="rotta-map-pill__icon" aria-hidden="true">
        <span class="i-lucide-map size-4" />
      </span>
      <span class="rotta-map-pill__text">{{ pillText || title }}</span>
      <span
        class="rotta-map-pill__close"
        role="button"
        tabindex="0"
        aria-label="Fechar mapa"
        @click.stop="closeRouteMap"
        @keydown.enter.stop.prevent="closeRouteMap"
      >
        <span class="i-lucide-x size-3.5" aria-hidden="true" />
      </span>
    </button>
  </Teleport>
</template>

<style scoped>
.rotta-map-window {
  position: fixed;
  z-index: 70;
  display: flex;
  flex-direction: column;
  min-width: 0;
  overflow: hidden;
  background: var(--rotta-contact-panel-bg, rgb(var(--solid-2)));
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 28px 70px rgb(0 0 0 / 0.26),
    0 8px 22px rgb(0 0 0 / 0.12);
}

.rotta-map-window.is-maximized {
  inset: 0.75rem;
  width: auto;
  height: auto;
}

.rotta-map-window.is-dragging {
  user-select: none;
}

.rotta-map-window.is-dragging :deep(iframe) {
  pointer-events: none;
}

.rotta-map-window__bar {
  position: relative;
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  height: 3rem;
  padding: 0 0.875rem;
  cursor: grab;
  touch-action: none;
  border-bottom: 1px solid rgb(var(--slate-12) / 0.08);
}

.is-dragging .rotta-map-window__bar {
  cursor: grabbing;
}

.rotta-map-window__lights {
  position: relative;
  z-index: 1;
  display: flex;
  gap: 0.5rem;
}

.rotta-map-light {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: center;
  width: 1.375rem;
  height: 1.375rem;
  min-width: 0;
  min-height: 0;
  padding: 0;
  margin: 0;
  line-height: 0;
  font-size: 0.75rem;
  color: rgb(0 0 0 / 0.6);
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(0 0 0 / 0.12);
}

.rotta-map-light > span {
  display: block;
  width: 0.75rem;
  height: 0.75rem;
  margin: 0;
}

.rotta-map-light.is-close {
  color: #fff;
  background: #e0574f;
}

.rotta-map-light.is-min {
  background: #e7b33f;
}

.rotta-map-light.is-max {
  background: #5ab55a;
}

.rotta-map-window__title {
  position: absolute;
  inset-inline: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.375rem;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  pointer-events: none;
}

.rotta-map-window__body {
  flex: 1 1 auto;
  min-height: 0;
  padding: 0.875rem;
}

.rotta-map-window__grip {
  position: absolute;
  right: 0;
  bottom: 0;
  width: 1.25rem;
  height: 1.25rem;
  cursor: nwse-resize;
  touch-action: none;
  background: linear-gradient(
    135deg,
    transparent 0 55%,
    rgb(var(--slate-12) / 0.25) 55% 62%,
    transparent 62% 72%,
    rgb(var(--slate-12) / 0.25) 72% 79%,
    transparent 79%
  );
}

.rotta-map-pill {
  position: fixed;
  right: 1.25rem;
  bottom: 1.25rem;
  z-index: 70;
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  max-width: min(26rem, calc(100vw - 2.5rem));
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

.rotta-map-pill__icon {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #fff;
  background: #2f8f5b;
  border-radius: 999px;
}

.rotta-map-pill__text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-map-pill__close {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  place-items: center;
  color: rgb(var(--slate-11));
  border-radius: 999px;
}

.rotta-map-pill__close:hover {
  background: rgb(var(--slate-3));
}

.rotta-map-window-enter-active,
.rotta-map-window-leave-active {
  transition:
    opacity 200ms cubic-bezier(0.23, 1, 0.32, 1),
    transform 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-map-window-enter-from,
.rotta-map-window-leave-to {
  opacity: 0;
  transform: scale(0.97);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-map-window-enter-active,
  .rotta-map-window-leave-active {
    transition: opacity 150ms ease;
  }

  .rotta-map-window-enter-from,
  .rotta-map-window-leave-to {
    transform: none;
  }
}
</style>

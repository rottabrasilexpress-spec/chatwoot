<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import {
  RESIZE_EDGES,
  useFloatingWindow,
} from 'dashboard/composables/useFloatingWindow';

// A macOS window over the dashboard: traffic lights, a toolbar to drag it by,
// eight edges to resize it and a pill when minimised. The conversation stays
// usable underneath. On a phone it fills the screen.
const props = defineProps({
  label: { type: String, required: true },
  pill: { type: String, default: '' },
  width: { type: Number, default: 920 },
  height: { type: Number, default: 700 },
  minWidth: { type: Number, default: 440 },
  minHeight: { type: Number, default: 380 },
  // Follows the height of its content until it is moved or resized.
  fit: { type: Boolean, default: false },
  // Opens against the right edge, and remembers where it was left.
  side: { type: Boolean, default: false },
  storageKey: { type: String, default: '' },
  // The content fills the window and scrolls by itself.
  flush: { type: Boolean, default: false },
  // Which place its pill takes when several windows are minimised.
  pillSlot: { type: Number, default: 0 },
});
const emit = defineEmits(['close']);
const minimized = defineModel('minimized', { type: Boolean, default: false });

const {
  bringToFront,
  dragging,
  filled,
  fitHeight,
  isSmallScreen,
  maximized,
  startGesture,
  toggleMaximize,
  windowStyle,
} = useFloatingWindow({
  width: props.width,
  height: props.height,
  minWidth: props.minWidth,
  minHeight: props.minHeight,
  side: props.side,
  storageKey: props.storageKey,
});

const root = ref(null);
const focus = async () => {
  bringToFront();
  await nextTick();
  root.value?.focus({ preventScroll: true });
};
const bar = ref(null);
const content = ref(null);
let observer = null;
const BODY_PADDING = 32;
onMounted(() => {
  focus();
  if (!props.fit || typeof ResizeObserver === 'undefined') return;
  observer = new ResizeObserver(() => {
    const height = content.value?.offsetHeight;
    if (height) fitHeight(height + bar.value.offsetHeight + BODY_PADDING);
  });
  observer.observe(content.value);
});
onBeforeUnmount(() => observer?.disconnect());
watch(minimized, value => !value && focus());

const onBarDoubleClick = event => {
  if (!event.target.closest('button, a')) toggleMaximize();
};

defineExpose({ focus });
</script>

<template>
  <Teleport to="body">
    <Transition name="rw" appear>
      <section
        v-show="!minimized"
        ref="root"
        class="rotta-fin rw"
        :class="{ 'is-filled': filled, 'is-dragging': dragging }"
        :style="windowStyle"
        role="dialog"
        tabindex="-1"
        :aria-label="label"
        @pointerdown.capture="bringToFront"
        @keydown.esc.stop="emit('close')"
      >
        <header
          ref="bar"
          class="rw__bar"
          @pointerdown="startGesture('move', $event)"
          @dblclick="onBarDoubleClick"
        >
          <div class="rw__lights" role="group" aria-label="Janela">
            <button
              type="button"
              class="is-close"
              aria-label="Fechar"
              title="Fechar"
              @click="emit('close')"
            >
              <span class="i-lucide-x" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="is-min"
              aria-label="Minimizar"
              title="Minimizar"
              @click="minimized = true"
            >
              <span class="i-lucide-minus" aria-hidden="true" />
            </button>
            <button
              v-if="!isSmallScreen"
              type="button"
              class="is-max"
              :aria-label="maximized ? 'Restaurar tamanho' : 'Maximizar'"
              :title="maximized ? 'Restaurar' : 'Maximizar'"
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
          <div class="rw__center"><slot name="center" /></div>
          <div v-if="!isSmallScreen" class="rw__actions">
            <slot name="actions" />
          </div>
        </header>
        <div class="rw__body" :class="{ 'is-flush': flush }">
          <div ref="content"><slot /></div>
        </div>
        <footer v-if="isSmallScreen && $slots.actions" class="rw__foot">
          <slot name="actions" />
        </footer>
        <template v-if="!filled">
          <span
            v-for="edge in RESIZE_EDGES"
            :key="edge"
            class="rw-edge"
            :class="`is-${edge}`"
            aria-hidden="true"
            @pointerdown="startGesture(edge, $event)"
          />
        </template>
      </section>
    </Transition>
    <div
      v-if="minimized"
      class="rotta-fin rw-pill"
      :style="{ '--rw-slot': pillSlot }"
    >
      <button
        type="button"
        class="rw-pill__open"
        title="Voltar à janela"
        @click="minimized = false"
      >
        <span class="rw-pill__icon" aria-hidden="true">
          <slot name="pill-icon">
            <span class="i-lucide-file-text size-4" />
          </slot>
        </span>
        <span class="rw-pill__text">{{ pill || label }}</span>
        <slot name="pill-badge" />
      </button>
      <button
        type="button"
        class="rw-pill__close"
        aria-label="Fechar"
        title="Fechar"
        @click="emit('close')"
      >
        <span class="i-lucide-x size-3.5" aria-hidden="true" />
      </button>
    </div>
  </Teleport>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.rw {
  position: fixed;
  display: flex;
  flex-direction: column;
  min-width: 0;
  overflow: hidden;
  background: var(--f-paper);
  border-radius: 1.125rem;
  outline: none !important;
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.2),
    0 28px 70px rgb(30 20 10 / 0.3),
    0 8px 22px rgb(30 20 10 / 0.14);
}

.rw.is-filled {
  inset: 0.75rem;
}

.rw.is-dragging {
  user-select: none;
}

.rw__bar {
  display: grid;
  flex: 0 0 auto;
  grid-template-columns: minmax(0, 1fr) auto minmax(0, 1fr);
  gap: 0.75rem;
  align-items: center;
  min-height: 3.375rem;
  padding: 0 0.875rem;
  cursor: grab;
  touch-action: none;
  border-bottom: 1px solid var(--f-line);
  container: rw-bar / inline-size;
}

.is-dragging .rw__bar {
  cursor: grabbing;
}

.rw__lights {
  display: flex;
  gap: 0.5rem;
}

.rw__lights button {
  display: grid;
  place-items: center;
  width: 1.375rem;
  height: 1.375rem;
  padding: 0;
  color: rgb(0 0 0 / 0.6);
  border: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(0 0 0 / 0.12);
}

.rw__lights span {
  display: block;
  width: 0.75rem;
  height: 0.75rem;
}

.rw__lights .is-close {
  color: #fff;
  background: #e0574f;
}

.rw__lights .is-min {
  background: #e7b33f;
}

.rw__lights .is-max {
  background: #5ab55a;
}

.rw__center {
  min-width: 0;
}

.rw__actions {
  display: flex;
  gap: 0.5rem;
  justify-content: flex-end;
  white-space: nowrap;
}

.rw__body {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1rem 0.625rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-gutter: stable both-edges;
  scrollbar-width: thin;
  container-type: inline-size;
}

.rw__body.is-flush {
  padding: 0;
  overflow: hidden;
  scrollbar-gutter: auto;
}

.rw__body.is-flush > div {
  height: 100%;
}

.rw__foot {
  display: flex;
  flex: 0 0 auto;
  gap: 0.5rem;
  padding: 0.625rem 0.75rem calc(0.625rem + env(safe-area-inset-bottom));
  border-top: 1px solid var(--f-line);
}

.rw__foot > :deep(*) {
  flex: 1 1 0;
}

.rw-edge {
  position: absolute;
  touch-action: none;
}

.rw-edge.is-n,
.rw-edge.is-s {
  inset-inline: 0.875rem;
  height: 0.375rem;
  cursor: ns-resize;
}

.rw-edge.is-e,
.rw-edge.is-w {
  inset-block: 0.875rem;
  width: 0.375rem;
  cursor: ew-resize;
}

.rw-edge.is-n {
  top: 0;
}

.rw-edge.is-s {
  bottom: 0;
}

.rw-edge.is-e {
  right: 0;
}

.rw-edge.is-w {
  left: 0;
}

.rw-edge.is-ne,
.rw-edge.is-nw,
.rw-edge.is-se,
.rw-edge.is-sw {
  width: 1.125rem;
  height: 1.125rem;
}

.rw-edge.is-ne {
  top: 0;
  right: 0;
  cursor: nesw-resize;
}

.rw-edge.is-nw {
  top: 0;
  left: 0;
  cursor: nwse-resize;
}

.rw-edge.is-se {
  right: 0;
  bottom: 0;
  cursor: nwse-resize;
}

.rw-edge.is-sw {
  bottom: 0;
  left: 0;
  cursor: nesw-resize;
}

/* Above the map's and the Financeiro's pills when all are minimised. */
.rw-pill {
  position: fixed;
  right: 1.25rem;
  bottom: calc(7.75rem + var(--rw-slot, 0) * 3.25rem);
  z-index: 70;
  display: inline-flex;
  align-items: center;
  max-width: min(24rem, calc(100vw - 2.5rem));
  height: 2.75rem;
  padding: 0 0.5rem 0 0.375rem;
  background: var(--f-card);
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 12px 30px rgb(30 20 10 / 0.24);
}

.rw-pill__open {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  min-width: 0;
  height: 100%;
  padding: 0 0.25rem 0 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: inherit;
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.rw-pill__icon {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border-radius: 999px;
}

.rw-pill__text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rw-pill__close {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.rw-pill__close:hover {
  background: var(--f-field);
}

@media (max-width: 720px) {
  .rw.is-filled {
    inset: 0;
    border-radius: 0;
  }

  .rw__bar {
    grid-template-columns: auto minmax(0, 1fr);
    padding: 0 0.75rem;
  }

  .rw__center {
    display: flex;
    justify-content: flex-end;
  }

  .rw__lights button {
    width: 1.75rem;
    height: 1.75rem;
  }

  .rw__body:not(.is-flush) {
    padding: 0.75rem 0.75rem 1.25rem;
  }
}

.rw-enter-active,
.rw-leave-active {
  transition:
    opacity 200ms var(--f-ease),
    transform 220ms var(--f-ease);
}

.rw-enter-from,
.rw-leave-to {
  opacity: 0;
  transform: scale(0.97);
}

@media (prefers-reduced-motion: reduce) {
  .rw-enter-from,
  .rw-leave-to {
    transform: none;
  }
}
</style>

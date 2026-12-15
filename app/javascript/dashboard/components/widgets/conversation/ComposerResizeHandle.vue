<script setup>
import { onBeforeUnmount, onMounted, ref, useTemplateRef } from 'vue';
import { useI18n } from 'vue-i18n';

// A grab bar on the top edge of the composer: drag it up for a taller text
// area, down for a shorter one. Double-click (or Home) goes back to the
// automatic size. The choice is kept on this computer.
const STORAGE_KEY = 'rotta.composerHeight';
const MIN = 36;
const STEP = 24;

const { t } = useI18n();
const handle = useTemplateRef('handle');
const height = ref(0);
const dragging = ref(false);
let box = null;
let start = null;

const maxHeight = () => Math.round(window.innerHeight * 0.6);
const clamp = value => Math.min(maxHeight(), Math.max(MIN, Math.round(value)));
const editorOf = () => box?.querySelector('.ProseMirror-woot-style');

const apply = value => {
  height.value = value;
  if (!box) return;
  if (value) box.style.setProperty('--rotta-editor-height', `${value}px`);
  else box.style.removeProperty('--rotta-editor-height');
  box.classList.toggle('rotta-composer--sized', !!value);
};

const save = value => {
  try {
    if (value) localStorage.setItem(STORAGE_KEY, String(value));
    else localStorage.removeItem(STORAGE_KEY);
  } catch (error) {
    // Private mode: the size lasts until the page reloads.
  }
};

const currentHeight = () =>
  height.value || editorOf()?.getBoundingClientRect().height || 80;

const onPointerMove = event => {
  if (!start) return;
  apply(clamp(start.height + (start.y - event.clientY)));
};

const onPointerUp = event => {
  if (!start) return;
  handle.value?.releasePointerCapture?.(event.pointerId);
  start = null;
  dragging.value = false;
  save(height.value);
};

const onPointerDown = event => {
  if (event.button !== 0) return;
  event.preventDefault();
  start = { y: event.clientY, height: currentHeight() };
  dragging.value = true;
  handle.value?.setPointerCapture?.(event.pointerId);
};

const reset = () => {
  apply(0);
  save(0);
};

const onKeydown = event => {
  const moves = { ArrowUp: STEP, ArrowDown: -STEP };
  if (event.key in moves) {
    event.preventDefault();
    const value = clamp(currentHeight() + moves[event.key]);
    apply(value);
    save(value);
  } else if (event.key === 'Home') {
    event.preventDefault();
    reset();
  }
};

onMounted(() => {
  box = handle.value?.closest('.reply-box') || null;
  let saved = 0;
  try {
    saved = Number(localStorage.getItem(STORAGE_KEY)) || 0;
  } catch (error) {
    saved = 0;
  }
  if (saved) apply(clamp(saved));
});

onBeforeUnmount(() => {
  start = null;
});
</script>

<template>
  <div
    ref="handle"
    class="rotta-composer-handle"
    :class="{ 'is-dragging': dragging }"
    role="separator"
    aria-orientation="horizontal"
    tabindex="0"
    :aria-label="t('CONVERSATION.REPLYBOX.RESIZE')"
    :aria-valuenow="height || undefined"
    :aria-valuemin="MIN"
    :title="t('CONVERSATION.REPLYBOX.RESIZE_HINT')"
    @pointerdown="onPointerDown"
    @pointermove="onPointerMove"
    @pointerup="onPointerUp"
    @pointercancel="onPointerUp"
    @dblclick="reset"
    @keydown="onKeydown"
  >
    <span class="rotta-composer-handle__pill" aria-hidden="true" />
  </div>
</template>

<style scoped>
.rotta-composer-handle {
  position: absolute;
  top: -0.5rem;
  left: 50%;
  z-index: 2;
  display: grid;
  width: 4rem;
  height: 1rem;
  place-items: center;
  cursor: ns-resize;
  touch-action: none;
  transform: translateX(-50%);
  border-radius: 999px;
}

.rotta-composer-handle__pill {
  width: 2.25rem;
  height: 0.3125rem;
  background: rgb(var(--slate-12) / 0.18);
  border-radius: 999px;
  transition:
    background-color 150ms ease,
    width 150ms cubic-bezier(0.23, 1, 0.32, 1);
}

@media (hover: hover) and (pointer: fine) {
  .rotta-composer-handle:hover .rotta-composer-handle__pill {
    width: 2.75rem;
    background: rgb(var(--slate-12) / 0.32);
  }
}

.rotta-composer-handle.is-dragging .rotta-composer-handle__pill {
  width: 2.75rem;
  background: var(--mac-focus, rgb(var(--brand)));
}

.rotta-composer-handle:focus-visible {
  outline: 2px solid var(--mac-focus, rgb(var(--brand)));
  outline-offset: 1px;
}
</style>

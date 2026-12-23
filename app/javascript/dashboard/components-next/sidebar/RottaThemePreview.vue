<script setup>
import { computed } from 'vue';

// A drawing of the chat painted with the colours given, not with the ones in
// use. `part` puts a ring around one area, so its name needs no explanation.
const props = defineProps({
  colors: { type: Object, required: true },
  large: { type: Boolean, default: false },
  part: { type: String, default: '' },
});

const vars = computed(() =>
  Object.fromEntries(
    Object.entries(props.colors).map(([name, value]) => [`--p-${name}`, value])
  )
);
const ring = name => ({ 'is-part': props.part === name });
</script>

<template>
  <span
    class="rotta-theme-mini"
    :class="{ 'is-large': large, 'shows-canvas': part === 'canvas' }"
    :style="vars"
    aria-hidden="true"
  >
    <span class="rotta-theme-mini__side" :class="ring('side')">
      <i /><i :class="ring('accent')" /><i /><i />
    </span>
    <span class="rotta-theme-mini__list" :class="ring('list')">
      <i /><i /><i />
    </span>
    <span class="rotta-theme-mini__chat" :class="ring('canvas')">
      <i class="is-bar" :class="ring('bar')" />
      <i class="is-in" :class="ring('in')" />
      <i class="is-out" :class="ring('out')" />
      <i class="is-field" :class="ring('field')">
        <b :class="ring('accent')" />
      </i>
      <i v-if="large" class="is-notice" :class="ring('notice')" />
    </span>
    <slot />
  </span>
</template>

<style scoped lang="scss">
$ease: cubic-bezier(0.23, 1, 0.32, 1);

.rotta-theme-mini {
  position: relative;
  display: grid;
  grid-template-columns: 26% 30% 1fr;
  height: 4.25rem;
  overflow: hidden;
  background: var(--p-canvas);
  border-radius: 0.75rem;
  box-shadow: 0 0 0 1px rgb(var(--slate-12) / 0.14);
  transition:
    box-shadow 180ms $ease,
    transform 180ms $ease;

  i {
    display: block;
  }
}

.rotta-theme-mini__side,
.rotta-theme-mini__list {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  padding: 0.5rem 0.25rem 0;

  i {
    height: 0.3125rem;
    border-radius: 999px;
  }
}

.rotta-theme-mini__side {
  background: var(--p-side);

  i {
    background: var(--p-sideText);
    opacity: 0.32;
  }

  i:nth-child(2) {
    height: 0.5rem;
    background: var(--p-accent);
    border-radius: 0.1875rem;
    opacity: 1;
  }

  i:nth-child(3) {
    width: 80%;
  }

  i:nth-child(4) {
    width: 65%;
  }
}

.rotta-theme-mini__list {
  gap: 0.375rem;
  background: var(--p-list);

  i {
    height: 0.625rem;
    background: rgb(128 124 118 / 0.24);
    border-radius: 0.1875rem;
  }
}

.rotta-theme-mini__chat {
  position: relative;
  background: var(--p-canvas);

  .is-bar {
    height: 0.625rem;
    background: var(--p-bar);
  }

  .is-in,
  .is-out {
    position: absolute;
    height: 0.75rem;
    border-radius: 0.25rem;
    box-shadow: 0 0.5px 1px rgb(0 0 0 / 0.14);
  }

  .is-in {
    inset-block-start: 0.9375rem;
    inset-inline-start: 0.25rem;
    width: 48%;
    background: var(--p-in);
  }

  .is-out {
    inset-block-start: 1.9375rem;
    inset-inline-end: 0.25rem;
    width: 58%;
    background: var(--p-out);
  }

  .is-field {
    position: absolute;
    inset-inline: 0.1875rem;
    inset-block-end: 0.1875rem;
    height: 0.75rem;
    background: var(--p-field);
    border-radius: 0.25rem;
  }

  b {
    position: absolute;
    inset-block-start: 0.125rem;
    inset-inline-end: 0.125rem;
    width: 0.5rem;
    height: 0.5rem;
    background: var(--p-accent);
    border-radius: 999px;
  }
}

/* The same drawing with room to tell the parts apart. */
.is-large {
  height: 9rem;
  border-radius: 0.875rem;

  .rotta-theme-mini__side,
  .rotta-theme-mini__list {
    gap: 0.5rem;
    padding: 0.75rem 0.5rem 0;
  }

  .rotta-theme-mini__side i {
    height: 0.4375rem;
  }

  .rotta-theme-mini__side i:nth-child(2) {
    height: 1rem;
    border-radius: 0.3125rem;
  }

  .rotta-theme-mini__list i {
    height: 1.375rem;
    border-radius: 0.375rem;
  }

  .is-bar {
    height: 1.25rem;
  }

  .is-in,
  .is-out {
    height: 1.375rem;
    border-radius: 0.5rem;
  }

  .is-in {
    inset-block-start: 1.75rem;
    inset-inline-start: 0.5rem;
  }

  .is-out {
    inset-block-start: 3.625rem;
    inset-inline-end: 0.5rem;
  }

  .is-field {
    inset-inline: 0.375rem;
    inset-block-end: 0.375rem;
    height: 1.625rem;
    border-radius: 0.5rem;
  }

  b {
    inset-block-start: 0.25rem;
    inset-inline-end: 0.25rem;
    width: 1.125rem;
    height: 1.125rem;
  }
}

.is-notice {
  position: absolute;
  inset-block-end: 2.375rem;
  inset-inline-start: 0.5rem;
  width: 40%;
  height: 1rem;
  background: var(--p-notice);
  border-radius: 0.3125rem;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.24);
}

/* White inside and dark outside: visible on any of the colours. */
.is-part {
  z-index: 1;
  box-shadow:
    0 0 0 2px #fff,
    0 0 0 3.5px rgb(20 20 20 / 0.72) !important;
}

.rotta-theme-mini__side.is-part,
.rotta-theme-mini__list.is-part,
.rotta-theme-mini__chat.is-part,
.is-bar.is-part {
  box-shadow:
    inset 0 0 0 1.5px rgb(20 20 20 / 0.72),
    inset 0 0 0 3.5px #fff !important;
}
</style>

<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import NewsStage from '../RottaNews/NewsStage.vue';
import StepBar from './StepBar.vue';
import { isCalm, useStepPlayer } from './useStepPlayer';

// The real screens of the chat, the same the guide of what is new uses, with a
// circle on what is being explained. A change in them shows up here by itself.
const props = defineProps({
  steps: { type: Array, required: true },
  corner: { type: Boolean, default: false },
});
const emit = defineEmits(['ready']);
const player = useStepPlayer(props.steps, () => emit('ready'));
const { index } = player;

const box = ref(null);
const stage = ref(null);
const size = ref({ width: 0, height: 0 });
const spot = ref(null);
let frame = 0;
let scrolledFor = -1;

const follow = () => {
  frame = requestAnimationFrame(follow);
  const own = box.value?.getBoundingClientRect();
  if (!own) return;
  if (own.width !== size.value.width || own.height !== size.value.height)
    size.value = { width: own.width, height: own.height };
  const { focus } = props.steps[index.value];
  const element = focus && stage.value?.$el?.querySelector(focus);
  if (!element) {
    spot.value = null;
    return;
  }
  if (scrolledFor !== index.value) {
    scrolledFor = index.value;
    const inside = stage.value.body;
    const tall = element.offsetHeight > inside.clientHeight * 0.8;
    const at =
      element.getBoundingClientRect().top -
      inside.getBoundingClientRect().top +
      inside.scrollTop;
    inside.scrollTo({
      top: tall
        ? at - 12
        : at - (inside.clientHeight - element.offsetHeight) / 2,
      behavior: isCalm() ? 'instant' : 'smooth',
    });
  }
  const at = element.getBoundingClientRect();
  const limits = stage.value.body.getBoundingClientRect();
  const top = Math.max(at.top - 5, limits.top);
  const bottom = Math.min(at.bottom + 5, limits.bottom);
  // Never wider than the screen it is on.
  const left = Math.max(at.left - 5, limits.left);
  const right = Math.min(at.right + 5, limits.right);
  const next = {
    left: left - own.left,
    top: top - own.top,
    width: right - left,
    height: bottom - top,
  };
  const old = spot.value;
  if (
    !old ||
    Object.keys(next).some(key => Math.abs(next[key] - old[key]) > 0.5)
  )
    spot.value = next.height > 8 ? next : null;
};
watch(index, async () => {
  spot.value = null;
  await nextTick();
  scrolledFor = -1;
});
onMounted(() => {
  frame = requestAnimationFrame(follow);
});
onBeforeUnmount(() => cancelAnimationFrame(frame));
</script>

<template>
  <div>
    <div ref="box" class="real" :class="{ 'is-corner': corner }">
      <NewsStage
        v-if="size.width"
        :key="steps[index].scene"
        ref="stage"
        :scene="steps[index].scene"
        :place="{
          kind: corner ? 'corner' : 'window',
          left: corner ? Math.max(0, (size.width - 384) / 2) : 0,
          top: 0,
          width: corner ? Math.min(384, size.width) : size.width,
          height: size.height,
        }"
      />
      <span
        v-if="spot"
        :key="index"
        class="real__ring"
        :style="{
          left: `${spot.left}px`,
          top: `${spot.top}px`,
          width: `${spot.width}px`,
          height: `${spot.height}px`,
        }"
        aria-hidden="true"
      />
    </div>
    <StepBar :steps="steps" :player="player" />
  </div>
</template>

<style scoped>
.real {
  position: relative;
  height: clamp(16rem, 42vh, 27rem);
}

.real :deep(.ns.is-window) {
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 18px 48px rgb(40 26 14 / 0.14);
}

.real__ring {
  position: absolute;
  z-index: 2;
  pointer-events: none;
  border: 2.5px solid var(--f-accent);
  border-radius: 1rem;
  box-shadow: 0 0 0 5px var(--f-accent-soft);
  animation: real-ring 380ms var(--f-ease);
}

@keyframes real-ring {
  from {
    opacity: 0;
    transform: scale(1.08);
  }
}

@media (prefers-reduced-motion: reduce) {
  .real__ring {
    animation: none;
  }
}
</style>

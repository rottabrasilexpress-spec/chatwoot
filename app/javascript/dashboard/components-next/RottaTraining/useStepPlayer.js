import { computed, onBeforeUnmount, ref, watch } from 'vue';

// Plays the steps of a scene one after the other, each long enough to read. Any
// click on the controls takes it from there; with less motion nothing moves by
// itself.
const READ = { least: 2200, base: 1300, letter: 52, typing: 34 };
export const readingTime = step =>
  Math.max(
    READ.least,
    READ.base +
      step.say.length * READ.letter +
      (step.type?.length || 0) * READ.typing
  );
export const isCalm = () =>
  !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

export const useStepPlayer = (steps, onSeen) => {
  const index = ref(0);
  const playing = ref(!isCalm());
  const isLast = computed(() => index.value === steps.length - 1);
  let clock = 0;
  const stop = () => {
    clearTimeout(clock);
    playing.value = false;
  };
  const plan = () => {
    clearTimeout(clock);
    if (!playing.value) return;
    clock = setTimeout(() => {
      if (document.hidden) plan();
      else if (isLast.value) playing.value = false;
      else index.value += 1;
    }, readingTime(steps[index.value]));
  };
  watch(
    index,
    () => {
      if (isLast.value) onSeen();
      plan();
    },
    { immediate: true }
  );
  const go = to => {
    stop();
    index.value = Math.min(Math.max(to, 0), steps.length - 1);
  };
  const toggle = () => {
    if (playing.value) {
      stop();
      return;
    }
    playing.value = true;
    if (isLast.value) index.value = 0;
    plan();
  };
  onBeforeUnmount(() => clearTimeout(clock));
  return { index, playing, isLast, go, toggle };
};

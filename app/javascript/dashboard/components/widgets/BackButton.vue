<script setup>
import router from '../../routes/index';
const props = defineProps({
  backUrl: {
    type: [String, Object],
    default: '',
  },
  buttonLabel: {
    type: String,
    default: '',
  },
  compact: {
    type: Boolean,
    default: false,
  },
});

// When the page we go back to is the one we came from, step back in the
// history instead of stacking it again. Stacking made the phone's own back
// gesture reopen the conversation that was just left.
const cameFrom = target => {
  const previous = window.history.state?.back;
  if (!previous) return false;
  try {
    return router.resolve(previous).path === router.resolve(target).path;
  } catch {
    return false;
  }
};

const goBack = () => {
  if (props.backUrl === '') {
    router.go(-1);
  } else if (cameFrom(props.backUrl)) {
    router.back();
  } else {
    router.replace(props.backUrl);
  }
};

const buttonStyleClass = props.compact ? 'text-sm' : 'text-base';
</script>

<template>
  <button
    type="button"
    class="rotta-back-button flex items-center gap-0.5 font-medium cursor-pointer text-n-slate-12 hover:bg-n-alpha-2 active:bg-n-alpha-3"
    :class="buttonStyleClass"
    @click.capture="goBack"
  >
    <i class="i-lucide-chevron-left size-5 shrink-0" aria-hidden="true" />
    {{ buttonLabel || $t('GENERAL_SETTINGS.BACK') }}
  </button>
</template>

<style scoped>
/* A 44px touch area shaped like the phone's own back control, without
   moving the header: the extra size goes into negative margin. */
.rotta-back-button {
  min-height: 2.75rem;
  margin-block: -0.5rem;
  margin-inline-start: -0.5rem;
  padding: 0 0.625rem 0 0.25rem;
  border-radius: 999px;
  -webkit-tap-highlight-color: transparent;
  transition: background-color 0.15s ease;
}

.rotta-back-button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}
</style>

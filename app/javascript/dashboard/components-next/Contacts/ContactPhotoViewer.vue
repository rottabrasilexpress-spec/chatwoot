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
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import { formatLocalPhone } from 'dashboard/helper/rottaPhone';

// The contact's photo, macOS Quick Look style: the page stays visible
// behind a light frosted glass, the photo floats in the middle with a soft
// glow of its own colours, and it starts from the small preview (blurred)
// and sharpens when the full-size photo arrives.
const props = defineProps({
  preview: { type: String, default: '' },
  full: { type: String, default: '' },
  name: { type: String, default: '' },
  phone: { type: String, default: '' },
});

const emit = defineEmits(['close']);
const { t } = useI18n();

const closeButton = ref(null);
const fullReady = ref(false);
const shown = computed(() => (fullReady.value ? props.full : props.preview));

watch(
  () => props.full,
  url => {
    fullReady.value = false;
    if (!url) return;
    const image = new Image();
    image.onload = () => {
      if (url === props.full) fullReady.value = true;
    };
    image.src = url;
  },
  { immediate: true }
);

const phoneText = computed(() => formatLocalPhone(props.phone));

const download = () => {
  const url = props.full || props.preview;
  if (!url) return;
  const link = document.createElement('a');
  link.href = url;
  link.download = `${(props.name || 'foto').replace(/[^\p{L}\p{N} _-]/gu, '').trim() || 'foto'}.jpg`;
  document.body.appendChild(link);
  link.click();
  link.remove();
};

const onKeydown = event => {
  if (event.key === 'Escape') {
    event.stopPropagation();
    emit('close');
  }
};

let previousFocus = null;
onMounted(async () => {
  previousFocus = document.activeElement;
  document.addEventListener('keydown', onKeydown, true);
  await nextTick();
  closeButton.value?.focus({ preventScroll: true });
});
onBeforeUnmount(() => {
  document.removeEventListener('keydown', onKeydown, true);
  previousFocus?.focus?.({ preventScroll: true });
});
</script>

<template>
  <TeleportWithDirection to="body">
    <div
      class="rotta-photo-look"
      role="dialog"
      aria-modal="true"
      :aria-label="t('CONVERSATION.HEADER.PROFILE_PHOTO')"
      @click.self="emit('close')"
    >
      <div class="rotta-photo-look__tools">
        <button
          type="button"
          class="rotta-photo-look__tool"
          :title="t('CONVERSATION.HEADER.DOWNLOAD_PHOTO')"
          :aria-label="t('CONVERSATION.HEADER.DOWNLOAD_PHOTO')"
          @click="download"
        >
          <span class="i-lucide-download size-[18px]" aria-hidden="true" />
        </button>
        <button
          ref="closeButton"
          type="button"
          class="rotta-photo-look__tool"
          :title="t('CONVERSATION.HEADER.CLOSE_PHOTO')"
          :aria-label="t('CONVERSATION.HEADER.CLOSE_PHOTO')"
          @click="emit('close')"
        >
          <span class="i-lucide-x size-5" aria-hidden="true" />
        </button>
      </div>

      <figure class="rotta-photo-look__figure" @click.self="emit('close')">
        <div class="rotta-photo-look__frame">
          <img
            v-if="shown"
            :src="shown"
            alt=""
            class="rotta-photo-look__glow"
            aria-hidden="true"
          />
          <img
            v-if="shown"
            :src="shown"
            :alt="name"
            class="rotta-photo-look__photo"
            :class="{ 'is-loading': !fullReady && !!full }"
            decoding="async"
          />
          <span
            v-if="!fullReady && full"
            class="rotta-photo-look__spinner"
            aria-hidden="true"
          />
        </div>
        <figcaption class="rotta-photo-look__caption">
          <strong>{{ name }}</strong>
          <span v-if="phoneText">{{ phoneText }}</span>
        </figcaption>
      </figure>
    </div>
  </TeleportWithDirection>
</template>

<style scoped>
.rotta-photo-look {
  position: fixed;
  inset: 0;
  z-index: 10000;
  display: grid;
  place-items: center;
  padding: 4.5rem 1.5rem 2rem;
  background: rgb(250 247 242 / 0.5);
  backdrop-filter: blur(28px) saturate(1.15);
  -webkit-backdrop-filter: blur(28px) saturate(1.15);
  animation: rotta-look-fade 200ms ease-out;
}

:global(.dark) .rotta-photo-look {
  background: rgb(20 20 22 / 0.5);
}

.rotta-photo-look__tools {
  position: absolute;
  top: 1rem;
  inset-inline-end: 1rem;
  display: flex;
  gap: 0.5rem;
}

.rotta-photo-look__tool {
  display: grid;
  width: 2.5rem;
  height: 2.5rem;
  place-items: center;
  color: rgb(var(--slate-12));
  background: rgb(255 255 255 / 0.7);
  border: 0;
  border-radius: 999px;
  box-shadow:
    0 0 0 1px rgb(0 0 0 / 0.06),
    0 4px 14px rgb(0 0 0 / 0.08);
  cursor: pointer;
  transition:
    background-color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

:global(.dark) .rotta-photo-look__tool {
  background: rgb(60 60 64 / 0.7);
}

.rotta-photo-look__tool:hover {
  background: rgb(255 255 255 / 0.92);
}

:global(.dark) .rotta-photo-look__tool:hover {
  background: rgb(80 80 86 / 0.85);
}

.rotta-photo-look__tool:active {
  transform: scale(0.94);
}

.rotta-photo-look__tool:focus-visible {
  outline: 2px solid var(--mac-focus, rgb(var(--brand)));
  outline-offset: 2px;
}

.rotta-photo-look__figure {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 1rem;
  margin: 0;
  animation: rotta-look-in 260ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-photo-look__frame {
  position: relative;
  width: min(72vh, 34rem, calc(100vw - 3rem));
  aspect-ratio: 1;
}

.rotta-photo-look__glow {
  position: absolute;
  inset: 6%;
  width: 88%;
  height: 88%;
  object-fit: cover;
  border-radius: 2rem;
  filter: blur(48px) saturate(1.4);
  opacity: 0.55;
  transform: scale(1.12);
  pointer-events: none;
}

.rotta-photo-look__photo {
  position: relative;
  width: 100%;
  height: 100%;
  object-fit: cover;
  border-radius: 1.5rem;
  box-shadow:
    0 0 0 1px rgb(0 0 0 / 0.06),
    0 24px 60px rgb(0 0 0 / 0.22);
  transition: filter 320ms ease-out;
}

.rotta-photo-look__photo.is-loading {
  filter: blur(14px) saturate(1.1);
}

.rotta-photo-look__spinner {
  position: absolute;
  top: 50%;
  left: 50%;
  width: 1.75rem;
  height: 1.75rem;
  margin: -0.875rem 0 0 -0.875rem;
  border: 2.5px solid rgb(255 255 255 / 0.5);
  border-top-color: #fff;
  border-radius: 999px;
  animation: rotta-look-spin 800ms linear infinite;
}

.rotta-photo-look__caption {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.125rem;
  color: rgb(var(--slate-12));
  text-align: center;
}

.rotta-photo-look__caption strong {
  font-size: 1rem;
  font-weight: 600;
}

.rotta-photo-look__caption span {
  font-size: 0.8125rem;
  color: rgb(var(--slate-11));
  font-variant-numeric: tabular-nums;
}

@keyframes rotta-look-fade {
  from {
    opacity: 0;
  }
}

@keyframes rotta-look-in {
  from {
    opacity: 0;
    transform: scale(0.96);
  }
}

@keyframes rotta-look-spin {
  to {
    transform: rotate(360deg);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-photo-look,
  .rotta-photo-look__figure {
    animation-duration: 1ms;
  }
}

@media (prefers-reduced-transparency: reduce) {
  .rotta-photo-look {
    background: rgb(250 247 242 / 0.96);
    backdrop-filter: none;
  }
}
</style>

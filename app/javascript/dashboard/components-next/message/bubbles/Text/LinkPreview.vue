<script setup>
import { computed, ref, useTemplateRef, watch } from 'vue';
import { useIntersectionObserver } from '@vueuse/core';
import { linkHost, loadLinkPreview } from 'dashboard/helper/linkPreview';

// WhatsApp-style card for the first link of a message: picture, title,
// description and site. Loaded only when the bubble scrolls into view.
const props = defineProps({
  link: { type: String, required: true },
});

const root = useTemplateRef('root');
const preview = ref(null);
const visible = ref(false);

const { stop } = useIntersectionObserver(
  root,
  ([entry]) => {
    if (!entry?.isIntersecting) return;
    visible.value = true;
    stop();
  },
  { rootMargin: '200px' }
);

watch(
  [() => props.link, visible],
  async ([link, isVisible]) => {
    if (!isVisible || !link) return;
    preview.value = null;
    const result = await loadLinkPreview(link);
    if (link === props.link) preview.value = result;
  },
  { immediate: true }
);

const site = computed(() => preview.value?.site || linkHost(props.link));
// A wide picture goes on top, like WhatsApp; a small one sits at the side.
const wide = ref(false);
const onImageLoad = event => {
  const { naturalWidth: w, naturalHeight: h } = event.target;
  wide.value = w >= 300 && w / Math.max(h, 1) >= 1.3;
};
</script>

<template>
  <div ref="root" class="rotta-link-preview-slot">
    <a
      v-if="preview"
      :href="link"
      target="_blank"
      rel="noopener noreferrer nofollow"
      class="rotta-link-preview"
      :class="{ 'rotta-link-preview--wide': wide }"
      :title="link"
    >
      <img
        v-if="preview.image"
        :src="preview.image"
        alt=""
        class="rotta-link-preview__image"
        loading="lazy"
        decoding="async"
        @load="onImageLoad"
      />
      <span class="rotta-link-preview__text">
        <span v-if="preview.title" class="rotta-link-preview__title">
          {{ preview.title }}
        </span>
        <span
          v-if="preview.description"
          class="rotta-link-preview__description"
        >
          {{ preview.description }}
        </span>
        <span class="rotta-link-preview__site">{{ site }}</span>
      </span>
    </a>
  </div>
</template>

<style scoped>
/* Empty until the preview loads: it stays in the layout (so the observer can
   see it) and cancels the gap the bubble's column puts after it. */
.rotta-link-preview-slot:empty {
  height: 0;
  margin-bottom: -0.375rem;
}

.rotta-link-preview {
  display: flex;
  align-items: stretch;
  gap: 0;
  min-width: 0;
  max-width: 340px;
  margin: 0 -0.375rem;
  overflow: hidden;
  color: inherit;
  text-decoration: none;
  border-radius: 0.5rem;
  background: rgb(0 0 0 / 0.05);
  transition: background-color 150ms ease;
}

:global(.dark) .rotta-link-preview {
  background: rgb(255 255 255 / 0.06);
}

@media (hover: hover) and (pointer: fine) {
  .rotta-link-preview:hover {
    background: rgb(0 0 0 / 0.08);
  }

  :global(.dark) .rotta-link-preview:hover {
    background: rgb(255 255 255 / 0.1);
  }
}

.rotta-link-preview:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-link-preview--wide {
  flex-direction: column;
}

.rotta-link-preview__image {
  flex: 0 0 auto;
  width: 5.5rem;
  min-height: 5.5rem;
  object-fit: cover;
  background: rgb(0 0 0 / 0.06);
}

.rotta-link-preview--wide .rotta-link-preview__image {
  width: 100%;
  height: auto;
  min-height: 0;
  max-height: 11rem;
}

.rotta-link-preview__text {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  min-width: 0;
  padding: 0.5rem 0.625rem;
}

.rotta-link-preview__title {
  display: -webkit-box;
  overflow: hidden;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.3;
  color: rgb(var(--slate-12));
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

.rotta-link-preview__description {
  display: -webkit-box;
  overflow: hidden;
  font-size: 0.75rem;
  line-height: 1.35;
  color: rgb(var(--slate-11));
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

.rotta-link-preview__site {
  overflow: hidden;
  font-size: 0.6875rem;
  color: rgb(var(--slate-10));
  white-space: nowrap;
  text-overflow: ellipsis;
}
</style>

<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import { loadPdfjs } from 'dashboard/helper/pdfViewer';

// The pages of a PDF as pictures, for phones and tablets that do not show a
// PDF inside a page. Drawn one after the other, the first one as soon as it
// is ready.
const props = defineProps({
  blob: { type: Blob, required: true },
  // Places to point at: { page, x, y, width, height, label }, in fractions.
  marks: { type: Array, default: () => [] },
});

const MAX_PAGES = 30;
const MAX_WIDTH = 1600;

const { t } = useI18n();
const root = ref(null);
const canvases = ref([]);
const total = ref(0);
const drawn = ref(0);
const failed = ref(false);
let closed = false;
let pdf = null;

const drawPage = async number => {
  const page = await pdf.getPage(number);
  const canvas = canvases.value[number - 1];
  if (closed || !canvas) return;
  const base = page.getViewport({ scale: 1 });
  const sharp = Math.min(window.devicePixelRatio || 1, 2);
  const width = Math.min((root.value.clientWidth || 360) * sharp, MAX_WIDTH);
  const viewport = page.getViewport({ scale: width / base.width });
  canvas.width = Math.round(viewport.width);
  canvas.height = Math.round(viewport.height);
  await page.render({ canvasContext: canvas.getContext('2d'), viewport })
    .promise;
};

onMounted(async () => {
  try {
    const pdfjs = await loadPdfjs();
    const data = await props.blob.arrayBuffer();
    if (closed) return;
    pdf = await pdfjs.getDocument({ data }).promise;
    if (closed) {
      pdf.destroy();
      return;
    }
    total.value = pdf.numPages;
    await nextTick();
    for (
      let number = 1;
      number <= Math.min(total.value, MAX_PAGES) && !closed;
      number += 1
    ) {
      // One at a time: a phone has little memory for big pages.
      // eslint-disable-next-line no-await-in-loop
      await drawPage(number);
      drawn.value = number;
    }
  } catch {
    if (!closed && !drawn.value) failed.value = true;
  }
});

const goTo = number =>
  canvases.value[number - 1]?.scrollIntoView({
    block: 'center',
    behavior: 'smooth',
  });
const goToMark = index =>
  root.value
    ?.querySelector(`[data-mark="${index}"]`)
    ?.scrollIntoView({ block: 'center', behavior: 'smooth' });
defineExpose({ goTo, goToMark });

onBeforeUnmount(() => {
  closed = true;
  pdf?.destroy();
});
</script>

<template>
  <div ref="root" class="rotta-pdf-pages">
    <p v-if="failed" class="rotta-pdf-pages__status">
      <Icon icon="i-lucide-file-x" class="size-8" />
      {{ t('ROTTA_MESSAGE.DOCUMENT.PAGES_ERROR') }}
    </p>
    <template v-else>
      <p v-if="!drawn" class="rotta-pdf-pages__status">
        <Icon icon="i-lucide-loader-circle" class="size-7 animate-spin" />
        {{ t('ROTTA_MESSAGE.DOCUMENT.LOADING') }}
      </p>
      <div
        v-for="number in Math.min(total, MAX_PAGES)"
        v-show="number <= drawn"
        :key="number"
        class="rotta-pdf-pages__page"
      >
        <canvas
          ref="canvases"
          role="img"
          :aria-label="t('ROTTA_MESSAGE.DOCUMENT.PAGE', { number, total })"
        />
        <template v-for="(mark, index) in marks" :key="index">
          <span
            v-if="mark.page === number"
            class="rotta-pdf-pages__mark"
            :data-mark="index"
            :style="{
              left: `${mark.x * 100}%`,
              top: `${mark.y * 100}%`,
              width: `${mark.width * 100}%`,
              height: `${mark.height * 100}%`,
            }"
          >
            {{ mark.label }}
          </span>
        </template>
      </div>
      <p v-if="drawn === MAX_PAGES && total > MAX_PAGES">
        {{
          t('ROTTA_MESSAGE.DOCUMENT.MORE_PAGES', { shown: MAX_PAGES, total })
        }}
      </p>
    </template>
  </div>
</template>

<style scoped>
.rotta-pdf-pages {
  display: flex;
  height: 100%;
  flex-direction: column;
  align-items: center;
  gap: 0.75rem;
  padding: 0.75rem;
  overflow: auto;
  color: rgb(var(--slate-11));
  font-size: 0.875rem;
  text-align: center;
  overscroll-behavior: contain;
}

.rotta-pdf-pages__page {
  position: relative;
  flex: 0 0 auto;
  max-width: 100%;
  background: #fff;
  border-radius: 6px;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.18);
}

.rotta-pdf-pages__page canvas {
  display: block;
  max-width: 100%;
  border-radius: inherit;
}

.rotta-pdf-pages__mark {
  position: absolute;
  display: grid;
  overflow: hidden;
  container-type: size;
  font-size: clamp(0.4375rem, 1.5cqw, 0.75rem);
  font-weight: 600;
  line-height: 1.15;
  color: #1f5f47;
  text-align: center;
  background: rgb(53 134 95 / 0.14);
  border: 1.5px dashed rgb(53 134 95 / 0.75);
  border-radius: 0.375rem;
  place-items: center;
}

.rotta-pdf-pages__status {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.75rem;
  margin: auto;
}
</style>

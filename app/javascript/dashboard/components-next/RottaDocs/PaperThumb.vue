<script setup>
import { onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { loadPdfjs } from 'dashboard/helper/pdfViewer';
import { isPicture, paperIcon } from './docPapers';

// The paper itself: the photo, or the first page of a PDF.
const props = defineProps({
  paper: { type: Object, required: true },
  width: { type: Number, default: 240 },
});
const canvas = ref(null);
const failed = ref(false);
const drawn = ref(false);
let closed = false;

const draw = async () => {
  failed.value = false;
  drawn.value = false;
  const { url } = props.paper;
  if (!url || isPicture(props.paper)) return;
  let pdf = null;
  try {
    const pdfjs = await loadPdfjs();
    const answer = await fetch(url);
    if (!answer.ok) throw new Error('file');
    const data = await answer.arrayBuffer();
    pdf = await pdfjs.getDocument({ data }).promise;
    const page = await pdf.getPage(1);
    if (closed || !canvas.value) return;
    const base = page.getViewport({ scale: 1 });
    const viewport = page.getViewport({ scale: props.width / base.width });
    canvas.value.width = Math.round(viewport.width);
    canvas.value.height = Math.round(viewport.height);
    await page.render({
      canvasContext: canvas.value.getContext('2d'),
      viewport,
    }).promise;
    drawn.value = true;
  } catch {
    failed.value = true;
  } finally {
    pdf?.destroy();
  }
};
onMounted(draw);
watch(() => props.paper.id, draw);
onBeforeUnmount(() => {
  closed = true;
});
</script>

<template>
  <img
    v-if="paper.url && isPicture(paper) && !failed"
    class="paper-thumb"
    :src="paper.url"
    alt=""
    @error="failed = true"
  />
  <span v-else-if="failed || !paper.url" class="paper-thumb is-icon">
    <span class="size-7" :class="paperIcon(paper)" aria-hidden="true" />
  </span>
  <canvas
    v-else
    v-show="drawn"
    ref="canvas"
    class="paper-thumb"
    aria-hidden="true"
  />
</template>

<style scoped>
.paper-thumb {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: top;
}

.paper-thumb.is-icon {
  display: grid;
  color: var(--f-ink-3);
  place-items: center;
}
</style>

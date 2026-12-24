<script setup>
import { computed, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { fileSize } from 'dashboard/helper/rottaReport';

// Photos and videos of a report: being sent (with progress and a way to take
// them out) or already sent (each one opens in another tab).
const props = defineProps({
  files: { type: Array, required: true },
  editable: { type: Boolean, default: false },
});
defineEmits(['remove', 'retry']);

const broken = ref({});
const srcOf = file => file.preview || file.url || '';
const kindOf = ({ type }) => String(type).split('/')[0];
const items = computed(() =>
  props.files.map(file => {
    const key = file.id || file.path;
    const kind = kindOf(file);
    return {
      file,
      key,
      kind,
      src: srcOf(file),
      // A photo this browser cannot draw (some of the iPhone's).
      drawn: ['image', 'video'].includes(kind) && !broken.value[key],
      icon:
        { image: 'i-lucide-image', video: 'i-lucide-film' }[kind] ||
        'i-lucide-file-text',
    };
  })
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <ul class="rep-files">
    <li
      v-for="{ file, key, kind, src, drawn, icon } in items"
      :key="key"
      :class="{ 'is-failed': file.failed }"
    >
      <component
        :is="editable ? 'span' : 'a'"
        class="rep-files__view"
        :href="editable ? undefined : src || undefined"
        :target="editable ? undefined : '_blank'"
        rel="noopener noreferrer"
        :title="editable ? file.name : `Abrir ${file.name}`"
      >
        <img
          v-if="drawn && kind === 'image' && src"
          :src="src"
          :alt="file.name"
          loading="lazy"
          @error="broken[key] = true"
        />
        <video
          v-else-if="drawn && src"
          :src="`${src}#t=0.1`"
          muted
          playsinline
          preload="metadata"
          @error="broken[key] = true"
        />
        <Icon v-else :icon="icon" class="rep-files__icon" />
        <span v-if="kind === 'video' && drawn && src" class="rep-files__play">
          <Icon icon="i-lucide-play" />
        </span>
        <span
          v-if="editable && !file.path && !file.failed"
          class="rep-files__bar"
          role="progressbar"
          :aria-valuenow="Math.round(file.progress * 100)"
          aria-valuemin="0"
          aria-valuemax="100"
          :aria-label="`Enviando ${file.name}`"
        >
          <i :style="{ transform: `scaleX(${file.progress})` }" />
        </span>
      </component>
      <button
        v-if="file.failed"
        type="button"
        class="rep-files__retry"
        @click="$emit('retry', file)"
      >
        Tentar de novo
      </button>
      <small v-else>{{ fileSize(file.size) }}</small>
      <button
        v-if="editable"
        type="button"
        class="rep-files__out"
        :aria-label="`Tirar ${file.name}`"
        title="Tirar"
        @click="$emit('remove', file)"
      >
        <Icon icon="i-lucide-x" />
      </button>
    </li>
  </ul>
</template>

<style scoped>
.rep-files {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(5.75rem, 1fr));
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.rep-files li {
  position: relative;
  min-width: 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
  text-align: center;
}

.rep-files__view {
  position: relative;
  display: grid;
  place-items: center;
  width: 100%;
  margin-bottom: 0.25rem;
  overflow: hidden;
  aspect-ratio: 4 / 3;
  background: var(--f-field);
  border-radius: 0.75rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.rep-files__view :is(img, video) {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.rep-files__icon {
  width: 1.5rem;
  height: 1.5rem;
  color: var(--f-ink-3);
}

.rep-files__play {
  position: absolute;
  display: grid;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  font-size: 0.875rem;
  color: #fff;
  background: rgb(20 14 10 / 0.55);
  border-radius: 999px;
}

.rep-files__bar {
  position: absolute;
  right: 0.375rem;
  bottom: 0.375rem;
  left: 0.375rem;
  height: 0.3125rem;
  overflow: hidden;
  background: rgb(20 14 10 / 0.4);
  border-radius: 999px;
}

.rep-files__bar i {
  display: block;
  height: 100%;
  background: #fff;
  border-radius: 999px;
  transform-origin: left;
  transition: transform 200ms linear;
}

.rep-files__out {
  position: absolute;
  top: -0.375rem;
  right: -0.375rem;
  display: grid;
  place-items: center;
  width: 1.5rem;
  height: 1.5rem;
  padding: 0;
  font-size: 0.75rem;
  color: var(--f-ink);
  background: var(--f-card);
  border: 0;
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 2px 6px rgb(30 20 10 / 0.2);
}

.is-failed .rep-files__view {
  box-shadow: inset 0 0 0 1.5px var(--f-brick);
}

.rep-files__retry {
  padding: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-brick);
  background: transparent;
  border: 0;
}

@media (pointer: coarse) {
  .rep-files__out {
    width: 2rem;
    height: 2rem;
  }

  .rep-files__retry {
    min-height: 2rem;
  }
}
</style>

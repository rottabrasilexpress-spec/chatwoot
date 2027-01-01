<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { kindOf, when } from 'dashboard/helper/rottaAnnouncements';
import { roleOf } from 'dashboard/helper/rottaTeam';

// The announcement as the person reads it: the same in the preview.
const props = defineProps({
  item: { type: Object, required: true },
  note: { type: String, default: 'Comunicado interno' },
});

// Served by the site, outside the bundle.
const MARK = '/brand-assets/rottabrasil-mark-transparent.png';

const kind = computed(() => kindOf(props.item.kind));
const initial = computed(() => (props.item.author?.name || 'R')[0]);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <article class="ann">
    <header>
      <img :src="MARK" alt="" />
      <span>
        <b>Rotta Brasil Express</b>
        <small>{{ note }}</small>
      </span>
      <time>{{ item.sent_at ? when(item.sent_at) : 'Hoje' }}</time>
    </header>
    <div class="ann__body" tabindex="0">
      <span
        v-if="item.kind !== 'notice'"
        class="ann__kind"
        :class="`is-${item.kind}`"
      >
        <Icon :icon="kind.icon" /> {{ kind.name }}
      </span>
      <h2>{{ item.title }}</h2>
      <p>{{ item.body }}</p>
    </div>
    <footer v-if="item.author">
      <span class="ann__face">
        <img v-if="item.author.photo" :src="item.author.photo" alt="" />
        <template v-else>{{ initial }}</template>
      </span>
      <span>
        <b>{{ item.author.name }}</b>
        <small v-if="item.author.role">{{
          roleOf(item.author.role).name
        }}</small>
      </span>
    </footer>
    <slot />
  </article>
</template>

<style scoped>
.ann {
  display: flex;
  flex-direction: column;
  min-height: 0;
  overflow: hidden;
  font-size: 0.875rem;
  color: var(--f-ink-2);
  background: var(--f-card);
  border-radius: 1.25rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.ann header,
.ann footer {
  display: flex;
  flex-shrink: 0;
  gap: 0.75rem;
  align-items: center;
  padding: 0.875rem 1.25rem;
}

.ann header {
  border-bottom: 1px solid var(--f-line);
}

.ann header img {
  width: 2rem;
  height: 2rem;
  object-fit: contain;
}

.ann header > span,
.ann footer > span:last-child {
  flex: 1;
  min-width: 0;
}

.ann b {
  display: block;
  font-weight: 600;
  color: var(--f-ink);
}

.ann small,
.ann time {
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.ann__body {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1.25rem;
  overflow-y: auto;
  outline-offset: -2px;
}

.ann h2 {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 700;
  line-height: 1.3;
  letter-spacing: -0.015em;
  color: var(--f-ink);
  overflow-wrap: anywhere;
}

.ann__body p {
  margin: 0.625rem 0 0;
  font-size: 0.9375rem;
  line-height: 1.55;
  color: var(--f-ink);
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}

.ann__kind {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  padding: 0.25rem 0.625rem;
  margin-bottom: 0.625rem;
  font-size: 0.75rem;
  font-weight: 600;
  border-radius: 999px;
}

.ann__kind.is-important {
  color: #82560f;
  background: rgb(201 139 34 / 0.17);
}

.ann__kind.is-praise {
  color: #22694a;
  background: rgb(59 147 103 / 0.16);
}

:global(.dark .ann__kind.is-important) {
  color: #e3b765;
}

:global(.dark .ann__kind.is-praise) {
  color: #7fcaa3;
}

.ann__face {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  overflow: hidden;
  font-weight: 600;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 999px;
}

.ann__face img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.ann footer {
  border-top: 1px solid var(--f-line);
}
</style>

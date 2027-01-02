<script setup>
import { computed, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// One card at a time: pode ou não pode. The reason shows either way.
const props = defineProps({
  yes: { type: String, required: true },
  no: { type: String, required: true },
  cards: { type: Array, required: true },
});
const emit = defineEmits(['ready', 'miss']);
const at = ref(0);
const answer = ref(null);
const right = ref(0);
const done = ref([]);
const card = computed(() => props.cards[at.value]);
const isOver = computed(() => done.value.length === props.cards.length);
const choose = value => {
  if (answer.value !== null) return;
  answer.value = value;
  const hit = value === card.value[1];
  if (hit) right.value += 1;
  else emit('miss');
  done.value = [...done.value, { card: card.value, hit }];
  if (done.value.length === props.cards.length) emit('ready');
};
const next = () => {
  at.value += 1;
  answer.value = null;
};
const lists = computed(() =>
  [true, false].map(value => ({
    name: value ? props.yes : props.no,
    value,
    cards: done.value.filter(({ card: one }) => one[1] === value),
  }))
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="ts">
    <div class="ts__card" :class="answer !== null && 'is-told'">
      <small>{{ at + 1 }} de {{ cards.length }}</small>
      <h3 :key="at">{{ card[0] }}</h3>
      <div v-if="answer === null" class="ts__choose">
        <button type="button" class="is-yes" @click="choose(true)">
          <Icon icon="i-lucide-check" /> {{ yes }}
        </button>
        <button type="button" class="is-no" @click="choose(false)">
          <Icon icon="i-lucide-x" /> {{ no }}
        </button>
      </div>
      <div v-else class="ts__why" role="status">
        <p>
          <b>{{ answer === card[1] ? 'Acertou.' : 'Não é bem assim.' }}</b>
          {{ card[2] }}
        </p>
        <button
          v-if="!isOver"
          type="button"
          class="fin-btn is-main"
          @click="next"
        >
          Próxima
        </button>
        <b v-else>{{ right }} de {{ cards.length }} de primeira</b>
      </div>
    </div>
    <div class="ts__lists">
      <section v-for="list in lists" :key="list.name">
        <h4>
          <Icon :icon="list.value ? 'i-lucide-check' : 'i-lucide-x'" />
          {{ list.name }}
        </h4>
        <p v-for="{ card: one } in list.cards" :key="one[0]">{{ one[0] }}</p>
        <p v-if="!list.cards.length" class="is-empty">Ainda vazio</p>
      </section>
    </div>
  </div>
</template>

<style scoped>
.ts {
  display: grid;
  grid-template-columns: minmax(0, 1.2fr) minmax(0, 1fr);
  gap: 1.25rem;
  align-items: start;
}

.ts__card {
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  min-height: 17rem;
  padding: 1.5rem;
  background: var(--f-card);
  border-radius: 1.25rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 18px 48px rgb(40 26 14 / 0.12);
}

.ts__card small {
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.ts h3 {
  margin: 1rem 0;
  font-size: 1.375rem;
  font-weight: 650;
  line-height: 1.3;
  color: var(--f-ink);
  text-wrap: balance;
  animation: ts-in 280ms var(--f-ease);
}

.ts__choose {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.625rem;
}

.ts__choose button {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  justify-content: center;
  min-height: 3.25rem;
  font-size: 1rem;
  font-weight: 650;
  border: 0;
  border-radius: 0.875rem;
  transition: transform 120ms var(--f-ease);
}

.ts__choose button:active {
  transform: scale(0.97);
}

.ts__choose .is-yes {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.ts__choose .is-no {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}

.ts__why {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  align-items: flex-end;
  justify-content: space-between;
  color: var(--f-ink);
}

.ts__why p {
  flex: 1 1 12rem;
  margin: 0;
  font-size: 1rem;
  line-height: 1.5;
}

.ts__why .fin-btn {
  min-height: 2.75rem;
  padding: 0 1.25rem;
  font-size: 0.9375rem;
}

.ts__lists {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 1rem;
}

.ts__lists h4 {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  margin: 0 0 0.5rem;
  font-size: 0.9375rem;
  font-weight: 650;
  color: var(--f-ink);
}

.ts__lists section:first-child h4 > :first-child {
  color: var(--f-sage);
}

.ts__lists section:last-child h4 > :first-child {
  color: var(--f-brick);
}

.ts__lists p {
  padding: 0.375rem 0;
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.35;
  color: var(--f-ink);
  border-top: 0.5px solid var(--f-line);
}

.ts__lists .is-empty {
  color: var(--f-ink-2);
}

@keyframes ts-in {
  from {
    opacity: 0;
    transform: translateX(1rem);
  }
}

@media (max-width: 760px) {
  .ts {
    grid-template-columns: minmax(0, 1fr);
  }

  .ts__card {
    min-height: 15rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .ts h3 {
    animation: none;
  }
}
</style>

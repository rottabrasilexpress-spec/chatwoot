<script setup>
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';
import { useStore } from 'vuex';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaAnnouncementsAPI from 'dashboard/api/rottaAnnouncements';
import { useAlert } from 'dashboard/composables';
import AnnouncementCard from './AnnouncementCard.vue';
import {
  KINDS,
  LIMITS,
  kindOf,
  when,
} from 'dashboard/helper/rottaAnnouncements';
import { teamWindow } from 'dashboard/helper/rottaTeam';

// Write to the team, see it as they will, and follow who already read.
const REFRESH = 15000;
const store = useStore();
const sent = ref([]);
const audience = ref([]);
const loading = ref(true);
const failed = ref(false);
const sending = ref(false);
const failure = ref('');
// More than one person: the first click asks.
const asking = ref(false);

const blank = () => ({
  request_id: crypto.randomUUID(),
  kind: 'notice',
  title: '',
  body: '',
  everyone: true,
  to: [],
});
const draft = reactive(blank());

const take = ({ data }) => {
  sent.value = data.sent;
  audience.value = data.audience;
};
const load = async () => {
  try {
    take(await RottaAnnouncementsAPI.list());
    failed.value = false;
  } catch {
    failed.value = loading.value;
  } finally {
    loading.value = false;
  }
};
const retry = () => {
  loading.value = true;
  load();
};
let timer = 0;
onMounted(() => {
  load();
  timer = setInterval(
    () => !document.hidden && !sending.value && load(),
    REFRESH
  );
});
onBeforeUnmount(() => clearInterval(timer));

const people = computed(() =>
  draft.everyone
    ? audience.value
    : audience.value.filter(({ id }) => draft.to.includes(id))
);
const first = name => String(name).split(' ')[0];
const names = list => list.map(({ name }) => first(name)).join(', ');
const ready = computed(
  () => people.value.length && draft.title.trim() && draft.body.trim()
);
const target = computed(() => {
  const { length } = people.value;
  if (length === 1) return `Enviar para ${first(people.value[0].name)}`;
  return length ? `Enviar para ${length} pessoas` : 'Enviar';
});
const preview = computed(() => {
  const me = store.getters.getCurrentUser || {};
  return {
    kind: draft.kind,
    title: draft.title.trim() || 'Assunto do comunicado',
    body: draft.body.trim() || 'A mensagem aparece aqui.',
    author: {
      name: me.available_name || me.name,
      photo: me.avatar_url,
      role: teamWindow.role,
    },
  };
});

const toggle = id => {
  asking.value = false;
  draft.to = draft.to.includes(id)
    ? draft.to.filter(item => item !== id)
    : [...draft.to, id];
};
const send = async () => {
  if (!ready.value || sending.value) return;
  if (people.value.length > 1 && !asking.value) {
    asking.value = true;
    return;
  }
  sending.value = true;
  failure.value = '';
  try {
    const { everyone, to, ...body } = draft;
    take(
      await RottaAnnouncementsAPI.send({
        ...body,
        to: everyone ? 'everyone' : to,
      })
    );
    Object.assign(draft, blank());
    useAlert('Comunicado enviado.');
  } catch (error) {
    failure.value =
      error?.response?.data?.error ||
      'Não deu para enviar. Confira a internet e tente de novo.';
  } finally {
    sending.value = false;
    asking.value = false;
  }
};
const readBy = item => item.people.filter(person => person.read_at).length;
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="tann">
    <p v-if="loading" class="tann__state" role="status">
      <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Abrindo os
      comunicados…
    </p>
    <div v-else-if="failed" class="tann__state" role="alert">
      Os comunicados não carregaram.
      <button type="button" class="fin-btn" @click="retry">
        Tentar de novo
      </button>
    </div>
    <template v-else>
      <p v-if="!audience.length" class="tann__state">
        Ainda não há ninguém para receber. Quando houver atendentes, você
        escreve para eles por aqui.
      </p>
      <div v-else class="tann__grid">
        <form class="tann__form" @submit.prevent="send">
          <h3>Novo comunicado</h3>
          <div class="tann__seg" role="radiogroup" aria-label="Para quem">
            <button
              type="button"
              role="radio"
              :aria-checked="draft.everyone"
              @click="(draft.everyone = true), (asking = false)"
            >
              Toda a equipe
            </button>
            <button
              type="button"
              role="radio"
              :aria-checked="!draft.everyone"
              @click="(draft.everyone = false), (asking = false)"
            >
              Escolher pessoas
            </button>
          </div>
          <p v-if="draft.everyone" class="tann__hint">
            {{ names(audience) }}
          </p>
          <div v-else class="tann__people">
            <button
              v-for="person in audience"
              :key="person.id"
              type="button"
              role="checkbox"
              :aria-checked="draft.to.includes(person.id)"
              @click="toggle(person.id)"
            >
              <Icon
                :icon="
                  draft.to.includes(person.id)
                    ? 'i-lucide-circle-check'
                    : 'i-lucide-circle'
                "
              />
              {{ person.name }}
            </button>
          </div>
          <div class="tann__seg" role="radiogroup" aria-label="Tipo">
            <button
              v-for="(kind, key) in KINDS"
              :key="key"
              type="button"
              role="radio"
              :aria-checked="draft.kind === key"
              @click="draft.kind = key"
            >
              {{ kind.name }}
            </button>
          </div>
          <label>
            Assunto
            <input
              v-model="draft.title"
              type="text"
              :maxlength="LIMITS.title"
              autocomplete="off"
              placeholder="Ex.: Reunião amanhã às 9h"
            />
          </label>
          <label>
            Mensagem
            <textarea
              v-model="draft.body"
              rows="5"
              :maxlength="LIMITS.body"
              placeholder="Escreva o que a equipe precisa saber"
            />
          </label>
          <p v-if="failure" role="alert" class="tann__error">{{ failure }}</p>
          <p v-if="asking" class="tann__hint" role="status">
            Vai para {{ names(people) }}. Aparece na tela de cada um agora.
          </p>
          <div class="tann__actions">
            <button
              v-if="asking"
              type="button"
              class="fin-btn"
              @click="asking = false"
            >
              Voltar
            </button>
            <button
              type="submit"
              class="fin-btn is-main"
              :disabled="!ready || sending"
            >
              {{ sending ? 'Enviando…' : asking ? 'Confirmar envio' : target }}
            </button>
          </div>
        </form>
        <section class="tann__preview" aria-label="Prévia">
          <h3>Como a pessoa vê</h3>
          <AnnouncementCard :item="preview" />
        </section>
      </div>

      <section v-if="sent.length" class="tann__sent">
        <h3>Enviados</h3>
        <details v-for="item in sent" :key="item.id">
          <summary>
            <Icon :icon="kindOf(item.kind).icon" />
            <span>
              <b>{{ item.title }}</b>
              <small>
                {{ when(item.sent_at)
                }}{{
                  item.mine ? '' : `, por ${item.author?.name || 'alguém'}`
                }}
              </small>
            </span>
            <em :class="{ 'is-all': readBy(item) === item.people.length }">
              {{ readBy(item) }} de {{ item.people.length }}
              {{ item.people.length === 1 ? 'leu' : 'leram' }}
            </em>
          </summary>
          <p>{{ item.body }}</p>
          <ul>
            <li v-for="person in item.people" :key="person.id">
              <Icon
                :icon="
                  person.read_at ? 'i-lucide-check-check' : 'i-lucide-clock'
                "
              />
              {{ person.name }}
              <small>
                {{
                  person.read_at
                    ? `Leu: ${when(person.read_at)}`
                    : 'Ainda não leu'
                }}
              </small>
            </li>
          </ul>
        </details>
      </section>
    </template>
  </div>
</template>

<style scoped>
.tann {
  padding: 0 0.375rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.tann p,
.tann h3 {
  margin: 0;
}

.tann h3 {
  font-size: 0.9375rem;
  font-weight: 650;
  color: var(--f-ink);
}

.tann__state {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  padding: 3rem 1rem;
  text-align: center;
}

.tann__grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
  gap: 1.25rem;
  align-items: start;
}

.tann__form,
.tann__preview {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  min-width: 0;
}

.tann__preview :deep(.ann__body) {
  max-height: 18rem;
}

.tann__seg {
  display: flex;
  gap: 0.125rem;
  padding: 0.1875rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.tann__seg button {
  flex: 1;
  min-height: 2rem;
  padding: 0 0.5rem;
  font-size: 0.8125rem;
  font-weight: 550;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
}

.tann__seg [aria-checked='true'] {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(30 20 10 / 0.12);
}

.tann__people {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}

.tann__people button {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 2rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.tann__people [aria-checked='true'] {
  font-weight: 600;
  box-shadow: inset 0 0 0 1.5px var(--rotta-accent-bottom, #a45730);
}

.tann label {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  font-size: 0.8125rem;
  font-weight: 550;
  color: var(--f-ink);
}

.tann .tann__form input,
.tann .tann__form textarea {
  width: 100%;
  padding: 0.625rem 0.75rem;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 400;
  color: var(--f-ink);
  resize: vertical;
  background: var(--f-field);
  border: 0;
  border-radius: 0.75rem;
  outline: none;
}

.tann .tann__form textarea {
  height: auto;
  min-height: 8.5rem;
  line-height: 1.5;
}

.tann input:focus-visible,
.tann textarea:focus-visible {
  box-shadow: 0 0 0 2px var(--rotta-accent-bottom, #a45730);
}

.tann__hint {
  font-size: 0.8125rem;
  line-height: 1.45;
}

.tann__error {
  color: var(--f-bad, #9a3f37);
}

.tann__actions {
  display: flex;
  gap: 0.5rem;
  justify-content: flex-end;
}

.tann__sent {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-top: 1.5rem;
}

.tann details {
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.tann summary {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 3rem;
  padding: 0.5rem 0.875rem;
  cursor: pointer;
  list-style: none;
}

.tann summary::-webkit-details-marker {
  display: none;
}

.tann summary > span:not([class*='i-']) {
  flex: 1;
  min-width: 0;
}

.tann summary b {
  display: block;
  overflow: hidden;
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.tann small {
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.tann em {
  flex-shrink: 0;
  padding: 0.1875rem 0.5625rem;
  font-size: 0.75rem;
  font-style: normal;
  font-weight: 600;
  background: var(--f-field);
  border-radius: 999px;
}

.tann em.is-all {
  color: #22694a;
  background: rgb(59 147 103 / 0.16);
}

:global(.dark .tann em.is-all) {
  color: #7fcaa3;
}

.tann details > p {
  padding: 0 0.875rem 0.75rem;
  line-height: 1.5;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}

.tann details ul {
  padding: 0.5rem 0.875rem 0.75rem;
  margin: 0;
  list-style: none;
  border-top: 1px solid var(--f-line);
}

.tann li {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.25rem 0;
  color: var(--f-ink);
}

.tann li small {
  margin-inline-start: auto;
  color: var(--f-ink-2);
}

@container (max-width: 40rem) {
  .tann__grid {
    grid-template-columns: minmax(0, 1fr);
  }
}

@media (max-width: 767px) {
  .tann__grid {
    grid-template-columns: minmax(0, 1fr);
  }
}

@media (pointer: coarse) {
  .tann__seg button,
  .tann__people button,
  .tann .fin-btn.fin-btn {
    min-height: 2.5rem;
  }

  .tann .tann__form input,
  .tann .tann__form textarea {
    font-size: 1rem;
  }
}
</style>

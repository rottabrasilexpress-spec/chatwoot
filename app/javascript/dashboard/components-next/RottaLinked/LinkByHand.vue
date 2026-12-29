<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import RottaLinkedMovesAPI from 'dashboard/api/rottaLinkedMoves';
import { firstName } from 'dashboard/helper/rottaLinkedMoves';

// Links two clients by hand: find the other person, say who asked for the quote.
const props = defineProps({
  contact: { type: Object, required: true },
  busy: { type: Boolean, default: false },
  linked: { type: Array, default: () => [] },
});
const emit = defineEmits(['link', 'close']);

const WAIT_MS = 300;
const query = ref('');
const people = ref([]);
const status = ref('idle');
const chosen = ref(null);
const quotedId = ref(null);
const relation = ref('');
const field = ref(null);
const quote = ref(null);
let timer = null;
let turn = 0;

const clean = computed(() => query.value.trim());
const me = computed(() => firstName(props.contact.name) || 'Este cliente');
const other = computed(() => firstName(chosen.value?.name));
const quoted = computed(() =>
  quotedId.value === props.contact.id ? me.value : other.value
);
const came = computed(() =>
  quotedId.value === props.contact.id ? other.value : me.value
);
const found = computed(() =>
  people.value.filter(person => !props.linked.includes(person.contact_id))
);

// A number nobody has yet: the person is created, linked and called.
const newPhone = computed(() => {
  const digits = clean.value
    .replace(/\D/g, '')
    .replace(/^(?:55)?0?(?=\d{11}$)/, '');
  return /^[1-9]{2}9\d{8}$/.test(digits) ? digits : '';
});
const prettyPhone = computed(() =>
  newPhone.value.replace(/^(\d{2})(\d{5})(\d{4})$/, '($1) $2-$3')
);
const newName = ref('');

const search = async () => {
  turn += 1;
  const mine = turn;
  try {
    const { data } = await RottaLinkedMovesAPI.people(
      props.contact.id,
      clean.value
    );
    if (mine !== turn) return;
    people.value = data.people || [];
    status.value = 'ready';
  } catch {
    if (mine === turn) status.value = 'error';
  }
};
watch(clean, value => {
  clearTimeout(timer);
  turn += 1;
  if (value.length < 2) {
    people.value = [];
    status.value = 'idle';
    return;
  }
  status.value = 'loading';
  timer = setTimeout(search, WAIT_MS);
});
onMounted(() => field.value?.focus());
onBeforeUnmount(() => {
  clearTimeout(timer);
  turn += 1;
});

const choose = async person => {
  chosen.value = person;
  quotedId.value = person.contact_id;
  await Promise.resolve();
  quote.value?.querySelector('[aria-pressed="true"]')?.focus();
};
const chooseNew = () => {
  chosen.value = {
    contact_id: null,
    phone: newPhone.value,
    name: newName.value.trim() || `Contato de ${me.value}`,
  };
  quotedId.value = props.contact.id;
};
const back = async () => {
  chosen.value = null;
  await Promise.resolve();
  field.value?.focus();
};
const submit = () => {
  if (props.busy || !chosen.value) return;
  emit('link', {
    person: chosen.value,
    quotedId: quotedId.value,
    relation: relation.value.trim(),
  });
};
const about = person =>
  [person.route, person.date, person.stage].filter(Boolean).join(' · ') ||
  'Sem mudança anotada';
</script>

<template>
  <form
    class="by-hand"
    aria-label="Ligar outra pessoa a esta mudança"
    @submit.prevent="submit"
    @keydown.esc.stop.prevent="emit('close')"
  >
    <template v-if="!chosen">
      <label class="by-hand__label" for="rotta-linked-q">
        Quem mais trata desta mudança?
      </label>
      <input
        id="rotta-linked-q"
        ref="field"
        v-model="query"
        inputmode="search"
        class="fin-input"
        placeholder="Nome ou WhatsApp"
        autocomplete="off"
        maxlength="80"
        @keydown.enter.prevent
      />
      <ul v-if="found.length" class="by-hand__list">
        <li v-for="person in found" :key="person.contact_id">
          <button type="button" @click="choose(person)">
            <strong>{{ person.name }}</strong>
            <small>{{ about(person) }}</small>
          </button>
        </li>
      </ul>
      <p v-else class="by-hand__hint" role="status">
        <template v-if="status === 'loading'">Procurando…</template>
        <template v-else-if="status === 'error'">
          Não consegui procurar. Tente de novo.
        </template>
        <template v-else-if="status === 'ready' && newPhone">
          Este número ainda não está no chat. A Isabela pode ligar os dois e
          chamar a pessoa.
        </template>
        <template v-else-if="status === 'ready'">
          Ninguém encontrado. Tente o WhatsApp com DDD.
        </template>
        <template v-else>
          O orçamento, a etapa e o contexto vão com quem continua.
        </template>
      </p>
      <template v-if="status === 'ready' && !found.length && newPhone">
        <label class="by-hand__label" for="rotta-linked-name">
          Nome da pessoa
        </label>
        <input
          id="rotta-linked-name"
          v-model="newName"
          class="fin-input"
          placeholder="Como ela se chama"
          autocomplete="off"
          maxlength="60"
          @keydown.enter.prevent="chooseNew"
        />
        <button type="button" class="fin-btn is-main" @click="chooseNew">
          Usar {{ prettyPhone }}
        </button>
      </template>
    </template>

    <p v-else-if="chosen.phone" class="by-hand__hint">
      {{ chosen.name }}, {{ prettyPhone }}. O orçamento de {{ me }} vai junto, e
      a Isabela chama a pessoa em cerca de 2 minutos.
    </p>
    <template v-else>
      <div ref="quote" class="by-hand__quote">
        <span id="rotta-linked-quoted" class="by-hand__label">
          Quem pediu o orçamento?
        </span>
        <div
          class="fin-segments"
          role="group"
          aria-labelledby="rotta-linked-quoted"
        >
          <button
            type="button"
            :class="{ 'is-on': quotedId === chosen.contact_id }"
            :aria-pressed="quotedId === chosen.contact_id"
            @click="quotedId = chosen.contact_id"
          >
            {{ other }}
          </button>
          <button
            type="button"
            :class="{ 'is-on': quotedId === contact.id }"
            :aria-pressed="quotedId === contact.id"
            @click="quotedId = contact.id"
          >
            {{ me }}
          </button>
        </div>
      </div>
      <label class="by-hand__label" for="rotta-linked-relation">
        O que {{ quoted }} é de {{ came }}? (opcional)
      </label>
      <input
        id="rotta-linked-relation"
        v-model="relation"
        class="fin-input"
        placeholder="Esposa, filho, empresa"
        autocomplete="off"
        maxlength="30"
      />
    </template>

    <div class="by-hand__actions">
      <button
        v-if="chosen"
        type="submit"
        class="fin-btn is-main"
        :disabled="busy"
      >
        <template v-if="busy">Ligando…</template>
        <template v-else>
          {{ chosen.phone ? 'Ligar e chamar' : 'Ligar os dois' }}
        </template>
      </button>
      <button v-if="chosen" type="button" class="fin-btn" @click="back">
        Trocar pessoa
      </button>
      <button type="button" class="fin-btn is-plain" @click="emit('close')">
        Cancelar
      </button>
    </div>
  </form>
</template>

<style scoped>
.by-hand {
  display: grid;
  gap: 0.5rem;
  margin: 0;
}

.by-hand__label {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--f-ink);
}

.by-hand__quote {
  display: grid;
  gap: 0.375rem;
  margin-bottom: 0.25rem;
}

.by-hand__hint {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.by-hand__list {
  display: grid;
  max-height: 16rem;
  padding: 0;
  margin: 0 -0.375rem;
  overflow-y: auto;
  list-style: none;
}

.by-hand__list button {
  display: grid;
  gap: 0.125rem;
  width: 100%;
  min-height: 2.75rem;
  padding: 0.375rem;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.by-hand__list button:focus-visible {
  outline-offset: -2px;
}

@media (hover: hover) and (pointer: fine) {
  .by-hand__list button:hover {
    background: var(--f-field);
  }
}

.by-hand__list strong {
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
}

.by-hand__list small {
  font-size: 0.75rem;
  line-height: 1.35;
  color: var(--f-ink-2);
}

.by-hand__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}
</style>

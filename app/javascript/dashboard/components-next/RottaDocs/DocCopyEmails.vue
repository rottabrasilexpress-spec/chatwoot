<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';

// The team's e-mails that get a copy of the signed document. The list is kept
// in the hub; the switch is only about this send.
const props = defineProps({ maker: { type: Object, required: true } });
const { emails, options } = props.maker;

const MAX = 4;
const typed = ref('');
const problem = ref('');
const suggested = computed(() =>
  emails.known.filter(item => !emails.saved.includes(item))
);
const isFull = computed(() => emails.saved.length >= MAX);
const add = async value => {
  const email = String(value).trim().toLowerCase();
  if (!email) return;
  if (!/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email)) {
    problem.value = 'Confira o e-mail: está faltando alguma parte.';
    return;
  }
  problem.value = '';
  if (emails.saved.includes(email)) {
    if (!options.emails.includes(email)) options.emails.push(email);
    typed.value = '';
    return;
  }
  const ok = await props.maker.saveEmails([...emails.saved, email]);
  if (!ok) {
    problem.value = 'Não deu para guardar agora. Tente de novo.';
    return;
  }
  options.emails.push(email);
  typed.value = '';
};
const remove = async email => {
  const left = emails.saved.filter(item => item !== email);
  if (await props.maker.saveEmails(left))
    options.emails = options.emails.filter(item => item !== email);
  else problem.value = 'Não deu para tirar agora. Tente de novo.';
};
const toggle = email => {
  options.emails = options.emails.includes(email)
    ? options.emails.filter(item => item !== email)
    : [...options.emails, email];
};
</script>

<template>
  <div class="copies">
    <ul v-if="emails.saved.length">
      <li v-for="email in emails.saved" :key="email">
        <label>
          <input
            type="checkbox"
            role="switch"
            :checked="options.emails.includes(email)"
            @change="toggle(email)"
          />
          <span>{{ email }}</span>
        </label>
        <button
          type="button"
          class="fin-btn is-plain"
          :aria-label="`Tirar ${email} da lista`"
          :disabled="emails.saving"
          @click="remove(email)"
        >
          <span class="i-lucide-x size-4" aria-hidden="true" />
        </button>
      </li>
    </ul>
    <form v-if="!isFull" @submit.prevent="add(typed)">
      <input
        id="doc-send-copy"
        v-model="typed"
        class="fin-input"
        type="email"
        inputmode="email"
        autocomplete="off"
        placeholder="Escreva um e-mail"
        aria-label="E-mail para receber a cópia"
        @input="problem = ''"
      />
      <button
        type="submit"
        class="fin-btn is-soft"
        :disabled="!typed.trim() || emails.saving"
      >
        {{ emails.saving ? 'Guardando…' : 'Guardar' }}
      </button>
    </form>
    <p v-if="suggested.length && !isFull" class="copies__known">
      Já usados:
      <button
        v-for="email in suggested"
        :key="email"
        type="button"
        class="fin-btn"
        :disabled="emails.saving"
        @click="add(email)"
      >
        <span class="i-lucide-plus size-3.5" aria-hidden="true" />
        {{ email }}
      </button>
    </p>
    <p v-if="problem" class="copies__problem" role="alert">{{ problem }}</p>
    <p v-else>
      Quem estiver ligado recebe o documento assinado. A lista fica guardada
      para os próximos envios.
    </p>
  </div>
</template>

<style scoped>
.copies {
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.copies ul {
  padding: 0;
  margin: 0;
  list-style: none;
}

.copies li {
  display: flex;
  align-items: center;
  min-height: 2.75rem;
  padding: 0 0.375rem 0 0.875rem;
  box-shadow: inset 0 -1px 0 var(--f-line);
}

.copies label {
  display: flex;
  flex: 1 1 auto;
  gap: 0.625rem;
  align-items: center;
  min-width: 0;
  min-height: 2.75rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 550;
  color: var(--f-ink);
}

.copies label span {
  min-width: 0;
  overflow-wrap: anywhere;
}

.copies label input {
  flex: 0 0 auto;
  width: 1.125rem !important;
  height: 1.125rem !important;
  margin: 0 !important;
  accent-color: #35865f;
}

.copies form {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.75rem 0.875rem 0;
  margin: 0;
}

.copies form .fin-btn {
  flex: 0 0 auto;
}

.copies p {
  padding: 0.625rem 0.875rem 0.75rem;
  margin: 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.copies__known {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
  padding-bottom: 0 !important;
}

.copies__known .fin-btn {
  min-height: 1.75rem;
  font-size: 0.75rem;
  overflow-wrap: anywhere;
}

.copies .copies__problem {
  color: var(--f-brick);
}
</style>

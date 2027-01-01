<script setup>
import { computed, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { INVITES, formatPhone, phoneReady } from 'dashboard/helper/rottaTeam';

// Call somebody by WhatsApp and decide who comes in. Nobody enters without the
// click on "Aprovar".
const props = defineProps({
  invites: { type: Array, required: true },
  busy: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['act']);

const phone = ref('');
const typed = event => {
  phone.value = formatPhone(event.target.value);
};
const send = () => {
  if (!phoneReady(phone.value) || props.busy) return;
  emit('act', { op: 'send', phone: phone.value }, () => {
    phone.value = '';
  });
};
const stateOf = invite => {
  if (invite.status === 'sent' && invite.delivery !== 'sent')
    return INVITES[invite.delivery] || INVITES.sent;
  if (invite.status === 'sent' && invite.opened) return INVITES.opened;
  return INVITES[invite.status] || INVITES.sent;
};
const waiting = computed(
  () => props.invites.filter(({ status }) => status === 'asked').length
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section class="tinv" aria-label="Convites">
    <form @submit.prevent="send">
      <label>
        Convidar para atender
        <input
          :value="phone"
          type="tel"
          inputmode="tel"
          autocomplete="off"
          placeholder="WhatsApp com DDD"
          @input="typed"
        />
      </label>
      <button
        type="submit"
        class="fin-btn is-main"
        :disabled="!phoneReady(phone) || busy"
      >
        {{ busy ? 'Enviando…' : 'Enviar convite' }}
      </button>
    </form>
    <p class="tinv__hint">
      A pessoa recebe um link no WhatsApp, faz o cadastro e espera a sua
      aprovação.
    </p>
    <p v-if="error" role="alert" class="tinv__error">{{ error }}</p>

    <ul v-if="invites.length" :aria-label="`Convites abertos, ${waiting}`">
      <li
        v-for="invite in invites"
        :key="invite.id"
        :class="{ 'is-asking': invite.status === 'asked' }"
      >
        <Icon :icon="stateOf(invite).icon" class="tinv__icon" />
        <span class="tinv__who">
          <b>{{ invite.name || formatPhone(invite.phone) }}</b>
          <small v-if="invite.name">
            {{ formatPhone(invite.phone) }}, {{ invite.email }}
          </small>
          <small>{{ stateOf(invite).text }}</small>
        </span>
        <div>
          <template v-if="invite.status === 'asked'">
            <button
              type="button"
              class="fin-btn"
              :disabled="busy"
              @click="emit('act', { op: 'refuse', id: invite.id })"
            >
              Recusar
            </button>
            <button
              type="button"
              class="fin-btn is-main"
              :disabled="busy"
              @click="emit('act', { op: 'approve', id: invite.id })"
            >
              Aprovar
            </button>
          </template>
          <template v-else>
            <button
              type="button"
              class="fin-btn"
              :disabled="busy"
              @click="emit('act', { op: 'cancel', id: invite.id })"
            >
              Cancelar
            </button>
            <button
              type="button"
              class="fin-btn"
              :disabled="busy"
              @click="emit('act', { op: 'resend', id: invite.id })"
            >
              Reenviar
            </button>
          </template>
        </div>
      </li>
    </ul>
  </section>
</template>

<style scoped>
.tinv {
  padding: 1rem;
  margin-bottom: 1rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.tinv form {
  display: flex;
  gap: 0.625rem;
  align-items: end;
}

.tinv label {
  flex: 1;
  min-width: 0;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
}

.tinv input {
  display: block;
  width: 100%;
  height: 2.5rem !important;
  padding: 0 0.75rem;
  margin: 0.375rem 0 0 !important;
  font-size: 1rem;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 0.75rem;
}

.tinv form .fin-btn {
  min-height: 2.5rem;
}

.tinv p {
  margin: 0.5rem 0 0;
  font-size: 0.8125rem;
  line-height: 1.45;
}

.tinv .tinv__error {
  color: var(--f-bad, #9a3f37);
}

.tinv ul {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0;
  margin: 0.875rem 0 0;
  list-style: none;
}

.tinv li {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  padding: 0.625rem 0.75rem;
  background: var(--f-field);
  border-radius: 0.875rem;
}

.tinv li.is-asking {
  background: var(--f-amber-soft);
}

.tinv .tinv__icon {
  flex-shrink: 0;
  width: 1.125rem;
  height: 1.125rem;
}

.tinv .tinv__who {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.tinv li b {
  font-weight: 600;
  color: var(--f-ink);
}

.tinv li small {
  font-size: 0.75rem;
  overflow-wrap: anywhere;
}

.tinv li div {
  display: flex;
  flex-shrink: 0;
  gap: 0.375rem;
}

@media (max-width: 560px) {
  .tinv form,
  .tinv li {
    flex-wrap: wrap;
  }

  .tinv label {
    flex-basis: 100%;
  }

  .tinv form .fin-btn,
  .tinv li div,
  .tinv li div .fin-btn {
    flex: 1 1 auto;
  }

  .tinv li div {
    width: 100%;
  }
}
</style>

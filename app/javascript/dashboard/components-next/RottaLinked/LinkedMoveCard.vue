<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { frontendURL } from 'dashboard/helper/URLHelper';
import RottaLinkedMovesAPI from 'dashboard/api/rottaLinkedMoves';
import SureButton from 'dashboard/components-next/RottaPayments/SureButton.vue';
import LinkByHand from './LinkByHand.vue';
import LinkRoad from './LinkRoad.vue';
import { useLinkedMoves } from './useLinkedMoves';
import {
  factsOf,
  firstName,
  isDoubt,
  linkMarks,
  noteOf,
  privateMark,
  roleText,
} from 'dashboard/helper/rottaLinkedMoves';

// "Mesma mudança" in the client's profile: who else talks about this move, what
// they were told, and the way to link, confirm or undo by hand.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  // Invented people of the news: nothing is asked of the server.
  sample: { type: Array, default: null },
});

const router = useRouter();
const { accountId } = useAccount();
const { links, status, load, show } = useLinkedMoves(() =>
  props.sample ? {} : props.contact
);
if (props.sample) show(props.sample);
const busy = ref(false);
const isLinking = ref(false);
const opener = ref(null);
// The mark that was just taken off, until the contact arrives without it.
const allowed = ref('');
const mark = computed(() => {
  const found = privateMark(props.contact);
  return found && allowed.value !== `${props.contact.id}:${found.at}`
    ? found
    : null;
});
const isEmpty = computed(
  () =>
    !mark.value &&
    !links.value.length &&
    !['loading', 'error'].includes(status.value)
);

watch(
  () => props.contact?.id,
  () => {
    isLinking.value = false;
  }
);

// The steps come with the contact, live; the rest of the card is asked for.
const roads = computed(() => {
  const marks = props.sample || linkMarks(props.contact);
  return Object.fromEntries(marks.map(item => [item.contact_id, item]));
});

const openTalk = link =>
  router.push(
    frontendURL(
      `accounts/${accountId.value}/conversations/${link.conversation_id}`
    )
  );

const save = async (call, done) => {
  if (busy.value) return false;
  const { id } = props.contact;
  busy.value = true;
  try {
    const { data } = await call(id);
    if (props.contact.id === id) show(data.links);
    useAlert(done);
    return true;
  } catch (error) {
    useAlert(
      error?.response?.data?.error || 'Não consegui salvar. Tente de novo.'
    );
    return false;
  } finally {
    busy.value = false;
  }
};

const confirm = link =>
  save(
    id => RottaLinkedMovesAPI.link(id, link.contact_id),
    `${firstName(link.name)} e este cliente estão na mesma mudança.`
  );
const retry = link =>
  save(
    id => RottaLinkedMovesAPI.link(id, link.contact_id),
    'Tentando de novo. Acompanhe aqui.'
  );
const undo = link =>
  save(
    id => RottaLinkedMovesAPI.undo(id, link.contact_id),
    'Vínculo desfeito. Nada foi apagado.'
  );
const allow = async () => {
  const key = `${props.contact.id}:${mark.value.at}`;
  const saved = await save(
    id => RottaLinkedMovesAPI.allow(id),
    'Marca de sigilo tirada.'
  );
  if (saved) allowed.value = key;
};
const closeForm = async () => {
  isLinking.value = false;
  await nextTick();
  opener.value?.focus();
};
const linkByHand = async ({ person, quotedId, relation }) => {
  const { phone, name } = person;
  const saved = await save(
    id =>
      RottaLinkedMovesAPI.link(id, person.contact_id, {
        quotedId,
        relation,
        ...(phone ? { phone, name } : {}),
      }),
    `${firstName(person.name)} e este cliente estão na mesma mudança.`
  );
  if (saved) closeForm();
};
</script>

<template>
  <section
    v-if="contact.id"
    class="rotta-fin linked"
    :class="{ 'is-empty': isEmpty && !isLinking }"
    aria-label="Mesma mudança"
  >
    <header v-if="!isEmpty || isLinking" class="linked__head">
      <span class="i-lucide-users-round linked__icon" aria-hidden="true" />
      <h3>Mesma mudança</h3>
    </header>

    <div v-if="mark" class="linked__private">
      <p>
        <span class="i-lucide-lock size-3.5" aria-hidden="true" />
        <strong>Pediu sigilo</strong>
        <span v-if="mark.day">em {{ mark.day }}</span>
      </p>
      <p class="linked__note">
        Não conte nada desta mudança a outra pessoa, nem que houve este pedido.
        A Isabela também não conta.
      </p>
      <SureButton
        class="linked__undo"
        label="Tirar a marca"
        sure="Liberar para outra pessoa?"
        :disabled="busy"
        @confirm="allow"
      />
    </div>

    <p v-if="status === 'error'" class="linked__note" role="alert">
      Não consegui carregar.
      <button type="button" class="fin-btn is-plain" @click="load">
        Tentar de novo
      </button>
    </p>
    <div
      v-else-if="status === 'loading' && !links.length"
      class="linked__wait"
      role="status"
      aria-label="Carregando quem está na mesma mudança"
    >
      <i /><i /><i />
    </div>

    <article
      v-for="link in links"
      :key="link.contact_id"
      class="linked__person"
    >
      <div class="linked__who">
        <p>
          <strong>{{ link.name }}</strong>
          <span>{{ roleText(link) }}</span>
        </p>
        <span v-if="isDoubt(link)" class="linked__doubt">Conferir</span>
      </div>
      <dl>
        <div v-for="fact in factsOf(link)" :key="fact.label">
          <dt>{{ fact.label }}</dt>
          <dd>{{ fact.value }}</dd>
        </div>
      </dl>
      <LinkRoad
        v-if="!isDoubt(link) && roads[link.contact_id]?.steps?.length"
        :steps="roads[link.contact_id].steps"
        :brief="roads[link.contact_id].brief"
        :busy="busy"
        @retry="retry(link)"
      />
      <p class="linked__note">{{ noteOf(link, firstName(link.name)) }}</p>
      <div class="linked__actions">
        <button
          v-if="isDoubt(link) && !mark"
          type="button"
          class="fin-btn is-main"
          :disabled="busy"
          @click="confirm(link)"
        >
          Confirmar vínculo
        </button>
        <button
          v-if="link.conversation_id"
          type="button"
          class="fin-btn"
          :aria-label="`Abrir a conversa de ${link.name}`"
          @click="openTalk(link)"
        >
          <span class="i-lucide-message-circle size-3.5" aria-hidden="true" />
          Abrir conversa
        </button>
        <SureButton
          class="linked__undo"
          :label="isDoubt(link) ? 'Não é a mesma' : 'Desfazer'"
          :sure="isDoubt(link) ? 'Tirar daqui?' : 'Desfazer vínculo?'"
          :disabled="busy"
          @confirm="undo(link)"
        />
      </div>
    </article>

    <LinkByHand
      v-if="isLinking"
      :contact="contact"
      :busy="busy"
      :linked="links.map(link => link.contact_id)"
      @link="linkByHand"
      @close="closeForm"
    />
    <button
      v-else-if="!mark"
      ref="opener"
      type="button"
      class="fin-btn is-plain linked__add"
      @click="isLinking = true"
    >
      <span class="i-lucide-user-plus size-3.5" aria-hidden="true" />
      {{ isEmpty ? 'Outra pessoa trata desta mudança' : 'Ligar mais alguém' }}
    </button>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.linked {
  display: grid;
  gap: 0.75rem;
  margin: 0.75rem 1rem 1rem;
  padding: 0.875rem;
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow: 0 0 0 1px var(--f-line);
}

/* Nobody else: only the way to say so, without a box of its own. */
.linked.is-empty {
  margin-block: 0.25rem 0.5rem;
  padding: 0;
  background: transparent;
  box-shadow: none;
}

.linked__head {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}

.linked__head h3 {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
  line-height: 1.25rem;
  color: var(--f-ink);
}

.linked__icon {
  width: 1rem;
  height: 1rem;
  color: var(--f-accent);
}

.linked__private {
  display: grid;
  gap: 0.375rem;
  justify-items: start;
  padding: 0.75rem;
  background: var(--f-amber-soft);
  border-radius: 0.625rem;
}

.linked__private p:first-child {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.linked__private strong {
  font-weight: 600;
}

.linked__private .linked__note {
  color: var(--f-ink);
}

/* The text of the button lines up with the text above it. */
.linked__private .linked__undo {
  margin-block: 0.125rem -0.25rem;
  margin-inline-start: -0.55rem;
}

.linked__person {
  display: grid;
  gap: 0.625rem;
  min-width: 0;
}

.linked__person + .linked__person {
  padding-top: 0.75rem;
  border-top: 1px solid var(--f-line);
}

.linked__who {
  display: flex;
  gap: 0.5rem;
  align-items: flex-start;
  justify-content: space-between;
}

.linked__who p {
  display: grid;
  min-width: 0;
  margin: 0;
  line-height: 1.35;
}

.linked__who strong {
  overflow-wrap: anywhere;
  font-size: 0.875rem;
  font-weight: 600;
}

.linked__who p span {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.linked__doubt {
  flex-shrink: 0;
  padding: 0.125rem 0.5rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 999px;
}

.linked dl {
  display: grid;
  gap: 0.25rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
}

.linked dl div {
  display: grid;
  grid-template-columns: 5rem minmax(0, 1fr);
  gap: 0.5rem;
}

.linked dt {
  font-weight: 400;
  color: var(--f-ink-2);
}

.linked dd {
  margin: 0;
  overflow-wrap: anywhere;
  color: var(--f-ink);
}

.linked__note {
  max-width: 60ch;
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.linked__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
}

.linked__add {
  justify-self: start;
  margin-top: -0.375rem;
  margin-inline-start: -0.55rem;
}

.linked__wait {
  display: grid;
  gap: 0.5rem;
}

.linked__wait i {
  height: 0.75rem;
  background: var(--f-field);
  border-radius: 0.375rem;
}

.linked__wait i:nth-child(2) {
  width: 80%;
}

.linked__wait i:nth-child(3) {
  width: 55%;
}
</style>

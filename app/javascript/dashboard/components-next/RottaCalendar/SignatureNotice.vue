<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NoticeCard from './NoticeCard.vue';
import SignatureAction from './SignatureAction.vue';
import { signKey } from 'dashboard/composables/useRottaCalendarAlerts';
import { whatsappParts } from 'dashboard/helper/driverGroup';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import {
  SIGNED_DOCS,
  askedText,
  signingPause,
  signingText,
  signingWhen,
} from 'dashboard/helper/rottaFinish';

// The client has not signed yet: who it is, how long is left, the message as
// the client will read it and what can be done, each thing with its own words.
const props = defineProps({
  rows: { type: Array, required: true },
  busy: { type: Object, required: true },
  // What is going out for each row: { step: link | message | done | half, sent }
  progress: { type: Object, default: () => ({}) },
  // Of each expired document: { people, deadline_at } or { error }.
  checks: { type: Object, default: () => ({}) },
  // Rows somebody has just told to stop: { 'id-doc': true }.
  stopped: { type: Object, default: () => ({}) },
  today: { type: String, required: true },
  open: { type: Boolean, default: false },
});
const emit = defineEmits([
  'toggle',
  'charge',
  'check',
  'write',
  'document',
  'chat',
  'later',
  'stop',
  'resume',
]);

const chosen = ref('');
const active = computed(() => {
  if (chosen.value === 'none') return '';
  const keys = props.rows.map(signKey);
  return keys.includes(chosen.value) ? chosen.value : keys[0];
});
// The whole message only when asked: the list keeps short.
const whole = ref('');
// The client that opens goes to the top of the list, with every button in sight.
const list = ref(null);
const pick = async (key, event) => {
  const line = event.currentTarget.parentElement;
  chosen.value = active.value === key ? 'none' : key;
  await nextTick();
  if (active.value !== key || !list.value) return;
  const top = line.offsetTop;
  list.value.scrollTo({ top, behavior: 'smooth' });
};

const describe = row => {
  const key = signKey(row);
  const check = props.checks[key];
  const what = row.doc === 'contract' ? 'o contrato' : 'o inventário';
  const expired = row.level === 'expired';
  // To another number, or when the hub says it cannot go: it is done by hand.
  const byHand = row.level === 'wrong' || Boolean(expired && check?.error);
  return {
    row,
    key,
    what,
    expired,
    byHand,
    check,
    name: SIGNED_DOCS[row.doc],
    who: clientFirstName(row.name) || 'o cliente',
    when: signingWhen(row),
    asked: askedText(row.asked, props.today),
    going: props.progress[key],
    canCharge: !byHand && (expired || row.can_remind),
  };
};
const items = computed(() => props.rows.map(describe));
const current = computed(() =>
  items.value.find(({ key }) => key === active.value)
);
watch(
  () => props.open && current.value?.expired && active.value,
  key => key && emit('check', current.value.row),
  { immediate: true }
);

const subtitle = computed(() =>
  props.rows.length === 1
    ? `${SIGNED_DOCS[props.rows[0].doc]} de ${props.rows[0].name}`
    : `${props.rows.length} documentos esperando`
);
const textOf = ({ row, canCharge, check }) =>
  signingText(row, { withLink: canCharge, sent: check });
const why = ({ row, check, what }) => {
  if (row.level === 'wrong')
    return `O link foi para um número que não é o desta conversa. Abra ${what}, cancele e envie para o número certo.`;
  if (row.level !== 'expired') return '';
  if (check?.error) return check.error;
  return row.driver_signed
    ? 'O prazo acabou e só o motorista assinou. No reenvio, os dois recebem o link novo e assinam de novo.'
    : 'O prazo acabou sem a assinatura. Vai o mesmo documento, com link e prazo novos.';
};
const chargeLabel = ({ expired, going, check }) => {
  if (going?.step === 'link')
    return expired ? 'Reenviando o documento…' : 'Enviando o lembrete…';
  if (going?.step === 'message') return 'Enviando a mensagem…';
  if (!expired) return 'Enviar lembrete agora';
  return check ? 'Reenviar o documento' : 'Conferindo o documento…';
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <NoticeCard
    title="Falta o cliente assinar"
    :subtitle="subtitle"
    label="Assinaturas pendentes"
    :open="open"
    @toggle="emit('toggle')"
  >
    <template #icon>
      <span class="cal-notice__tile is-sign">
        <Icon icon="i-lucide-signature" />
      </span>
    </template>

    <ul ref="list" class="cal-notice__list cal-sign">
      <li
        v-for="item in items"
        :key="item.key"
        :class="{ 'is-done': item.going?.step === 'done' }"
      >
        <div
          v-if="stopped[item.key]"
          class="cal-sign__stopped"
          role="status"
          data-act="stopped"
        >
          <span class="cal-sign__bell"><Icon icon="i-lucide-bell-off" /></span>
          <span class="cal-sign__quiet">
            <b>Parou de cobrar</b>
            <small>{{ item.name }} de {{ item.row.name }}</small>
          </span>
          <button
            type="button"
            class="fin-btn"
            data-act="resume"
            :disabled="busy[`stop-${item.key}`]"
            @click="emit('resume', item.row)"
          >
            {{ busy[`stop-${item.key}`] ? 'Voltando…' : 'Desfazer' }}
          </button>
        </div>
        <button
          v-else
          type="button"
          class="cal-notice__who"
          :aria-expanded="active === item.key"
          @click="pick(item.key, $event)"
        >
          <Avatar
            :name="item.row.name"
            :src="item.row.photo || ''"
            :size="36"
            rounded-full
          />
          <span class="cal-sign__who">
            <b>{{ item.row.name }}</b>
            <span class="cal-sign__when" :class="`is-${item.when.tone}`">
              {{ item.name }}. {{ item.when.text }}
            </span>
            <small v-if="item.asked">{{ item.asked }}</small>
            <small
              v-else-if="
                item.row.driver_signed && !item.expired && !item.byHand
              "
            >
              O motorista já assinou
            </small>
          </span>
          <span v-if="active !== item.key" class="cal-sign__open">
            {{
              item.expired ? 'Reenviar' : item.byHand ? 'Corrigir' : 'Cobrar'
            }}
          </span>
          <Icon v-else icon="i-lucide-chevron-up" class="cal-sign__fold" />
        </button>
        <button
          v-if="active !== item.key && !stopped[item.key] && !item.going"
          type="button"
          class="cal-sign__stop"
          title="O aviso some para toda a equipe"
          data-act="stop"
          :aria-label="`Parar de cobrar ${item.row.name}`"
          :disabled="busy[`stop-${item.key}`]"
          @click="emit('stop', item.row)"
        >
          <Icon icon="i-lucide-bell-off" />
          Parar de cobrar
        </button>

        <div
          v-if="active === item.key && !stopped[item.key]"
          class="cal-sign__more"
          aria-live="polite"
        >
          <template v-if="item.going?.step === 'done'">
            <ul class="cal-sign__sent">
              <li>
                <Icon icon="i-lucide-circle-check" />
                {{
                  item.expired
                    ? 'Documento reenviado pela ClickSign'
                    : 'Lembrete enviado pela ClickSign'
                }}
              </li>
              <li>
                <Icon icon="i-lucide-circle-check" />
                Mensagem enviada no WhatsApp
              </li>
            </ul>
            <button
              type="button"
              class="fin-btn cal-sign__chat"
              @click="emit('chat', item.row)"
            >
              Ver a conversa
            </button>
          </template>

          <template v-else-if="item.going?.step === 'half'">
            <p class="cal-sign__why">
              O link da ClickSign foi enviado, mas a mensagem no WhatsApp não
              saiu.
            </p>
            <SignatureAction
              icon="i-lucide-message-circle"
              label="Enviar a mensagem"
              hint="Só a mensagem. O link não vai de novo"
              main
              data-act="charge"
              @click="emit('charge', item.row)"
            />
          </template>

          <template v-else>
            <p v-if="why(item)" class="cal-sign__why">{{ why(item) }}</p>
            <div class="cal-sign__message">
              <p>
                {{
                  item.canCharge
                    ? `${item.who} vai receber no WhatsApp:`
                    : 'Mensagem pronta para o cliente:'
                }}
              </p>
              <button
                type="button"
                class="cal-sign__wall"
                :class="{ 'is-whole': whole === item.key }"
                :aria-expanded="whole === item.key"
                :aria-label="
                  whole === item.key
                    ? 'Recolher a mensagem'
                    : 'Ver a mensagem inteira'
                "
                @click="whole = whole === item.key ? '' : item.key"
              >
                <span class="cal-sign__bubble">
                  <template
                    v-for="(part, index) in whatsappParts(textOf(item))"
                    :key="index"
                  >
                    <strong v-if="part.bold">{{ part.text }}</strong>
                    <template v-else>{{ part.text }}</template>
                  </template>
                </span>
                <span v-if="whole !== item.key" class="cal-sign__all">
                  Ver a mensagem inteira
                </span>
              </button>
            </div>

            <div class="cal-sign__acts">
              <SignatureAction
                v-if="item.canCharge"
                :icon="item.expired ? 'i-lucide-send' : 'i-lucide-bell-ring'"
                :label="chargeLabel(item)"
                hint="Manda o link e esta mensagem"
                main
                data-act="charge"
                :loading="Boolean(item.going)"
                :disabled="Boolean(item.going) || (item.expired && !item.check)"
                @click="emit('charge', item.row)"
              />
              <SignatureAction
                v-if="item.byHand"
                icon="i-lucide-file-pen-line"
                :label="`Abrir ${item.what}`"
                hint="Confira os dados e envie de novo por lá"
                main
                data-act="document"
                @click="emit('document', item.row)"
              />
              <SignatureAction
                icon="i-lucide-message-square-text"
                :label="
                  item.expired || item.byHand
                    ? 'Avisar por texto'
                    : 'Cobrar por texto'
                "
                hint="Abre a conversa com o texto"
                :main="!item.canCharge && !item.byHand"
                data-act="write"
                :disabled="Boolean(item.going || busy[`write-${item.key}`])"
                @click="emit('write', item.row, signingText(item.row))"
              />
              <SignatureAction
                icon="i-lucide-alarm-clock"
                :label="`Lembrar ${signingPause(item.row.level)}`"
                hint="O aviso some agora e volta sozinho"
                data-act="later"
                :disabled="Boolean(item.going || busy[`later-${item.key}`])"
                @click="emit('later', item.row)"
              />
              <SignatureAction
                icon="i-lucide-bell-off"
                label="Parar de cobrar"
                hint="O aviso some para toda a equipe"
                data-act="stop"
                :disabled="Boolean(item.going || busy[`stop-${item.key}`])"
                @click="emit('stop', item.row)"
              />
            </div>
            <button
              v-if="!item.byHand"
              type="button"
              class="fin-btn is-plain cal-sign__doc"
              data-act="document"
              @click="emit('document', item.row)"
            >
              <Icon icon="i-lucide-file-text" />
              Abrir {{ item.what }}
            </button>
          </template>
        </div>
      </li>
    </ul>
  </NoticeCard>
</template>

<style scoped>
.cal-notices .cal-notice__list.cal-sign {
  position: relative;
  max-height: min(34rem, 62vh);
}

.cal-sign small {
  font-size: var(--t-xs);
}

.cal-notices .cal-notice__who > .cal-sign__who {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

/* Closed, each client says what a click opens. */
.cal-notices .cal-notice__who > .cal-sign__open {
  flex-shrink: 0;
  padding: 0.3125rem 0.75rem;
  font-size: var(--t-xs);
  font-weight: 650;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

/* Under the name, in line with it: seen without opening the client. */
.cal-sign__stop {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 2rem;
  padding: 0 0.625rem;
  margin: 0.25rem 0 -0.25rem 2.375rem;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-sign__stop:active:not(:disabled) {
  background: var(--f-field);
}

.cal-sign__stop:disabled {
  opacity: 0.62;
}

@media (hover: hover) {
  .cal-sign__stop:hover:not(:disabled) {
    color: var(--f-ink);
    background: var(--f-field);
  }
}

@media (pointer: coarse) {
  .cal-sign__stop {
    min-height: 2.75rem;
  }
}

.cal-sign__stopped {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-sign__bell {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  background: var(--f-field);
  border-radius: 999px;
}

.cal-sign__quiet {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.cal-sign__stopped b {
  font-weight: 600;
  color: var(--f-ink);
}

.cal-sign__fold {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-2);
}

.cal-sign__when {
  font-weight: 550;
}

.cal-sign__when.is-alert {
  color: var(--f-brick);
}

.cal-sign__when.is-soon {
  color: color-mix(in srgb, var(--f-amber), var(--f-ink) 15%);
}

.cal-sign__more {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  margin-top: 0.75rem;
}

.cal-sign__why,
.cal-sign__message > p {
  margin: 0;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink-2);
}

.cal-sign__message > p {
  margin-bottom: 0.3125rem;
  font-size: var(--t-xs);
  font-weight: 600;
}

/* The message as the client will read it, on the chat's own wallpaper. */
.cal-sign__wall {
  position: relative;
  display: block;
  width: 100%;
  max-height: 8.75rem;
  padding: 0.5rem;
  overflow: hidden;
  text-align: left;
  background: var(--rotta-wall, #ece3d5);
  border: 0;
  border-radius: 0.75rem;
}

.cal-sign__wall.is-whole {
  max-height: none;
}

.cal-sign__all {
  position: absolute;
  inset: auto 0 0;
  padding: 1.75rem 0 0.375rem;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--f-ink);
  text-align: center;
  background: linear-gradient(
    180deg,
    transparent,
    var(--rotta-wall, #ece3d5) 62%
  );
}

.dark .cal-sign__all {
  background: linear-gradient(
    180deg,
    transparent,
    var(--rotta-wall, #15130f) 62%
  );
}

.dark .cal-sign__wall {
  background: var(--rotta-wall, #15130f);
}

.cal-sign__bubble {
  display: block;
  padding: 0.5rem 0.625rem;
  font-size: var(--t-xs);
  line-height: 1.45;
  color: var(--rotta-ink, #22301b);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
  background: var(--rotta-wall-out, #dbe8c9);
  border-radius: 0.75rem 0.1875rem 0.75rem 0.75rem;
  box-shadow: 0 1px 1px rgb(60 45 30 / 0.14);
}

.dark .cal-sign__bubble {
  color: var(--rotta-ink, #eef4e6);
  background: var(--rotta-wall-out, #33462b);
}

.cal-sign__wall strong {
  font-weight: 650;
}

.cal-sign__acts {
  display: grid;
  gap: 0.4375rem;
}

.cal-sign__doc {
  align-self: center;
  margin: -0.125rem 0 -0.25rem;
}

.cal-sign__sent {
  display: grid;
  gap: 0.375rem;
  padding: 0;
  margin: 0;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-sage);
  list-style: none;
}

.cal-notices .cal-notice__list .cal-sign__sent li {
  display: flex;
  gap: 0.4375rem;
  align-items: center;
  padding: 0;
  border: 0;
}

.cal-sign__chat {
  align-self: flex-start;
}
</style>

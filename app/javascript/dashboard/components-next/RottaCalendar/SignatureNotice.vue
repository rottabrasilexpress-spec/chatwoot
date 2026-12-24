<script setup>
import { computed, ref } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import SureButton from '../RottaPayments/SureButton.vue';
import NoticeCard from './NoticeCard.vue';
import { signKey } from 'dashboard/composables/useRottaCalendarAlerts';
import { whatsappParts } from 'dashboard/helper/driverGroup';
import { signingReminder } from 'dashboard/helper/hubClientNotice';
import {
  SIGNED_DOCS,
  askedText,
  signingWhen,
} from 'dashboard/helper/rottaFinish';

// The client has not signed yet and the link has a deadline: who it is, how
// long is left and the message ready to go to the conversation.
const props = defineProps({
  rows: { type: Array, required: true },
  busy: { type: Object, required: true },
  today: { type: String, required: true },
  open: { type: Boolean, default: false },
});
const emit = defineEmits(['toggle', 'write', 'remind', 'document', 'later']);

const chosen = ref('');
const active = computed(() => {
  if (chosen.value === 'none') return '';
  const keys = props.rows.map(signKey);
  return keys.includes(chosen.value) ? chosen.value : keys[0];
});
// The whole message only when asked: the list keeps short.
const whole = ref('');
const pick = row => {
  const key = signKey(row);
  chosen.value = active.value === key ? 'none' : key;
};

const items = computed(() =>
  props.rows.map(row => ({
    row,
    key: signKey(row),
    name: SIGNED_DOCS[row.doc],
    when: signingWhen(row),
    // To another number or past the deadline, the document goes out again.
    redo: ['wrong', 'expired'].includes(row.level),
    asked: askedText(row.asked, props.today),
  }))
);
const textOf = row =>
  signingReminder(row.doc, { name: row.name, doc: row, delivered: row.over });
const subtitle = computed(() =>
  props.rows.length === 1
    ? `${SIGNED_DOCS[props.rows[0].doc]} de ${props.rows[0].name}`
    : `${props.rows.length} documentos esperando`
);
const why = row => {
  if (row.level === 'wrong')
    return 'O convite foi para um número que não é o desta conversa. Cancele e envie de novo.';
  return row.driver_signed
    ? 'Só o motorista assinou a tempo. Para valer, o documento precisa ser enviado de novo.'
    : 'O prazo acabou sem a assinatura. O documento precisa ser enviado de novo.';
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

    <ul class="cal-notice__list cal-sign">
      <li v-for="{ row, key, name, when, redo, asked } in items" :key="key">
        <button
          type="button"
          class="cal-notice__who"
          :aria-expanded="active === key"
          @click="pick(row)"
        >
          <Avatar
            :name="row.name"
            :src="row.photo || ''"
            :size="36"
            rounded-full
          />
          <span>
            <b>{{ row.name }}</b>
            <span class="cal-sign__when" :class="`is-${when.tone}`">
              {{ name }}. {{ when.text }}
            </span>
            <small v-if="asked">{{ asked }}</small>
            <small v-else-if="row.driver_signed && !redo">
              O motorista já assinou
            </small>
          </span>
        </button>

        <div v-if="active === key" class="cal-sign__more">
          <template v-if="redo">
            <p class="cal-sign__why">{{ why(row) }}</p>
            <button
              type="button"
              class="fin-btn is-main"
              @click="emit('document', row)"
            >
              <Icon icon="i-lucide-file-pen-line" />
              Abrir {{ row.doc === 'contract' ? 'o contrato' : 'o inventário' }}
            </button>
          </template>
          <template v-else>
            <button
              type="button"
              class="cal-sign__wall"
              :class="{ 'is-whole': whole === key }"
              :aria-expanded="whole === key"
              :aria-label="
                whole === key ? 'Recolher a mensagem' : 'Ver a mensagem inteira'
              "
              @click="whole = whole === key ? '' : key"
            >
              <span class="cal-sign__bubble">
                <template
                  v-for="(part, index) in whatsappParts(textOf(row))"
                  :key="index"
                >
                  <strong v-if="part.bold">{{ part.text }}</strong>
                  <template v-else>{{ part.text }}</template>
                </template>
              </span>
              <span v-if="whole !== key" class="cal-sign__all">
                Ver a mensagem inteira
              </span>
            </button>
            <button
              type="button"
              class="fin-btn is-good"
              :disabled="busy[`write-${key}`]"
              @click="emit('write', row, textOf(row))"
            >
              <Icon icon="i-lucide-message-square-text" />
              Pôr na conversa
            </button>
          </template>
          <div class="cal-sign__others">
            <SureButton
              v-if="!redo && row.can_remind"
              label="Lembrete da ClickSign"
              sure="Enviar o lembrete?"
              :disabled="busy[`remind-${key}`]"
              title="A ClickSign manda o link de novo no WhatsApp do cliente"
              @confirm="emit('remind', row)"
            />
            <button
              v-if="!redo"
              type="button"
              class="fin-btn is-plain"
              @click="emit('document', row)"
            >
              Documento
            </button>
            <button
              type="button"
              class="fin-btn is-plain"
              :disabled="busy[`later-${key}`]"
              title="Aviso de novo mais tarde"
              @click="emit('later', row)"
            >
              Depois
            </button>
          </div>
        </div>
      </li>
    </ul>
  </NoticeCard>
</template>

<style scoped>
.cal-sign {
  max-height: min(31rem, 62vh);
}

.cal-sign small {
  font-size: var(--t-xs);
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
  gap: 0.5rem;
  margin-top: 0.625rem;
}

.cal-sign__why {
  margin: 0;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink-2);
}

/* The message as the client will read it, on the chat's own wallpaper. */
.cal-sign__wall {
  position: relative;
  display: block;
  width: 100%;
  max-height: 9rem;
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
  padding: 2.25rem 0 0.5rem;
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

.cal-sign__others {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  margin: -0.125rem -0.375rem -0.25rem;
}
</style>

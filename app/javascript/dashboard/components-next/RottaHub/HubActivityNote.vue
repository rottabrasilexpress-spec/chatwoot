<script setup>
import { computed, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import NoteGlyph from './NoteGlyph.vue';
import { useAlert } from 'dashboard/composables';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import { putSigningVideo } from 'dashboard/helper/signingVideo';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { openPayments } from 'dashboard/helper/rottaPayments';
import { openCancelDialog } from 'dashboard/helper/moveCancel';
import { noticeStatus } from 'dashboard/helper/hubClientNotice';
import {
  noteFreight,
  noteIsPast,
  readTimelineNote,
} from 'dashboard/helper/rottaTimeline';
import { HUB_DOC_KEYS, readHubTrail } from 'dashboard/helper/rottaHubTrail';
import { docName } from './hubText';

// What happened to the contract, the payments and the dates, in the middle of
// the conversation. It never reaches the client: activity messages are not
// sent out.
const props = defineProps({
  content: { type: String, default: '' },
  attributes: { type: Object, default: () => ({}) },
  createdAt: { type: Number, default: 0 },
});

const store = useStore();
const { t } = useI18n();

const contact = computed(() => {
  const senderId = store.getters.getSelectedChat?.meta?.sender?.id;
  return (senderId && store.getters['contacts/getContact'](senderId)) || {};
});
const note = computed(() => props.attributes?.rottaHub || {});
const freights = computed(() => readHubTrail(contact.value)?.freights || []);
const freight = computed(() =>
  noteFreight(props.content, note.value, freights.value)
);
const freightId = computed(
  () => note.value.freightId || freight.value?.id || ''
);

const items = computed(() => {
  const context = {
    freight: freight.value,
    note: note.value,
    createdAt: props.createdAt,
  };
  const read = opened =>
    readTimelineNote(props.content, props.attributes, opened);
  const [first] = read(false);
  const opened = freight.value?.docs?.[first?.subject]?.state === 'viewed';
  return read(opened).map(item =>
    noteIsPast(item, context)
      ? {
          ...item,
          tone: 'off',
          // Who refused is a fact; the others said what was still to do.
          detail: item.state === 'refused' ? item.detail : '',
        }
      : item
  );
});

const freightLabel = computed(() => {
  const code = items.value[0]?.freightCode;
  if (!code) return '';
  const number = freight.value?.number;
  return number
    ? t('ROTTA_HUB.NOTE.FREIGHT_NUMBER', { number })
    : t('ROTTA_HUB.NOTE.FREIGHT', { code });
});
// "Pago" and "Falta" side by side, while the parcel is still open.
const isSplit = item => Boolean(item.missing) && item.tone !== 'off';
const splitShare = item => {
  // "R$ 2.000,00" -> 2000
  const [paid, missing] = [item.amount, item.missing].map(text =>
    Number(text.replace(/[^\d,]/g, '').replace(',', '.'))
  );
  return `${Math.round((paid / (paid + missing || 1)) * 100)}%`;
};
const detailOf = item =>
  [item.detail, freightLabel.value].filter(Boolean).join('. ');

const time = computed(() =>
  props.createdAt ? messageTimestamp(props.createdAt, 'HH:mm') : ''
);
const fullTime = computed(() =>
  props.createdAt ? messageTimestamp(props.createdAt, 'Pp') : ''
);

const docKeyOf = item => {
  if (item.subject === 'driver') return 'service_order';
  return HUB_DOC_KEYS.includes(item.subject) ? item.subject : '';
};
const isCanceled = item =>
  item.subject === 'move' && freight.value?.status === 'canceled';
const seeLabel = item => {
  if (!freightId.value) return '';
  if (item.subject === 'payment') return t('ROTTA_HUB.NOTE.SEE_PAYMENTS');
  if (isCanceled(item)) return t('ROTTA_HUB.NOTE.SEE_CANCELED');
  const key = docKeyOf(item);
  return key
    ? t('ROTTA_HUB.NOTE.SEE_DOC', {
        name: docName(t, key, true).toLocaleLowerCase('pt-BR'),
      })
    : '';
};
const see = item => {
  const target = {
    conversationId: store.getters.getSelectedChat?.id,
    freightId: freightId.value,
  };
  if (isCanceled(item)) {
    openCancelDialog({ ...target, contact: contact.value });
    return;
  }
  if (item.subject === 'payment') {
    openPayments({ ...target, contactId: contact.value.id });
    return;
  }
  openHubDoc({ ...target, contact: contact.value, docKey: docKeyOf(item) });
};

// Right after the document goes out, the next step is telling the client: the
// button opens the ready text while their signature is missing.
const canNotify = item =>
  ['sent', 'viewed'].includes(item.state) &&
  item.tone !== 'off' &&
  noticeStatus(
    item.subject,
    freight.value?.docs?.[item.subject],
    contact.value?.phone_number
  ) === 'send';

// The video that teaches how to sign, straight to the message field.
const isLoading = ref(false);
const sendVideo = async () => {
  if (isLoading.value) return;
  isLoading.value = true;
  const { notice } = await putSigningVideo({
    conversationId: store.getters.getSelectedChat?.id,
  });
  isLoading.value = false;
  useAlert(notice);
};
</script>

<template>
  <div class="rotta-fin tl-notes">
    <div
      v-for="(item, index) in items"
      :key="index"
      class="tl-note"
      :class="[`is-${item.tone}`, `is-${item.subject}`]"
    >
      <NoteGlyph :item="item" />
      <div class="tl-note__body">
        <div class="tl-note__top">
          <p v-if="item.amount && !isSplit(item)" class="tl-note__amount">
            {{ item.amount }}
          </p>
          <p v-else class="tl-note__title">{{ item.title }}</p>
          <time v-if="time" class="tl-note__time" :title="fullTime">
            {{ time }}
          </time>
        </div>
        <div v-if="isSplit(item)" class="tl-split">
          <div class="tl-split__bar" aria-hidden="true">
            <i :style="{ width: splitShare(item) }" />
          </div>
          <dl>
            <div>
              <dt>{{ t('ROTTA_HUB.NOTE.PAID') }}</dt>
              <dd class="is-in">{{ item.amount }}</dd>
            </div>
            <div>
              <dt>{{ t('ROTTA_HUB.NOTE.MISSING') }}</dt>
              <dd class="is-missing">{{ item.missing }}</dd>
            </div>
          </dl>
        </div>
        <div class="tl-note__bottom">
          <div class="min-w-0 flex-1">
            <p v-if="item.amount && !isSplit(item)" class="tl-note__title">
              {{ item.title }}
            </p>
            <p v-if="detailOf(item)" class="tl-note__detail">
              {{ detailOf(item) }}
            </p>
            <p v-if="item.quote" class="tl-note__detail">{{ item.quote }}</p>
          </div>
          <button
            v-if="seeLabel(item) && !canNotify(item)"
            type="button"
            class="tl-note__see"
            :aria-label="seeLabel(item)"
            :title="seeLabel(item)"
            @click="see(item)"
          >
            {{ t('ROTTA_HUB.NOTE.SEE') }}
          </button>
        </div>
        <div v-if="canNotify(item)" class="tl-note__actions">
          <button type="button" class="fin-btn is-soft" @click="see(item)">
            {{ t('ROTTA_HUB.NOTE.NOTIFY') }}
          </button>
          <button
            v-if="item.subject === 'contract'"
            type="button"
            class="fin-btn"
            :disabled="isLoading"
            @click="sendVideo"
          >
            <span
              class="size-3.5"
              :class="
                isLoading
                  ? 'i-lucide-loader-circle animate-spin'
                  : 'i-lucide-clapperboard'
              "
              aria-hidden="true"
            />
            {{ t('ROTTA_HUB.NOTE.VIDEO') }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.tl-notes {
  display: grid;
  gap: 1px;
  /* The message list is the container: never wider than the conversation. */
  width: min(27rem, 100cqi);
  max-width: 100%;
}

.tl-note {
  --tl-back: var(--f-card);

  display: flex;
  gap: 0.75rem;
  min-width: 0;
  padding: 0.75rem 0.875rem;
  background: var(--tl-back);
  border-radius: 0.25rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.tl-note:first-child {
  border-start-start-radius: 0.875rem;
  border-start-end-radius: 0.875rem;
}

.tl-note:last-child {
  border-end-start-radius: 0.875rem;
  border-end-end-radius: 0.875rem;
}

.tl-note.is-done {
  --tl-back: color-mix(in srgb, #35865f 11%, var(--f-card));
}

.tl-note.is-stop {
  --tl-back: color-mix(in srgb, #b24e44 10%, var(--f-card));
}

.tl-note.is-off {
  --tl-back: color-mix(in srgb, var(--f-card) 55%, var(--f-paper));
}

.tl-note__body {
  flex: 1 1 0;
  align-self: center;
  min-width: 0;
}

.tl-note__top,
.tl-note__bottom {
  display: flex;
  gap: 0.75rem;
  align-items: baseline;
  justify-content: space-between;
}

.tl-note__bottom {
  align-items: flex-end;
}

.tl-note p {
  margin: 0;
  overflow-wrap: anywhere;
}

.tl-note__title {
  font-size: 0.875rem;
  font-weight: 650;
  line-height: 1.35;
  letter-spacing: -0.01em;
  color: var(--f-ink);
}

.tl-note.is-off .tl-note__title {
  color: var(--f-ink-2);
}

.tl-note__amount {
  font-size: 1.1875rem;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.02em;
  color: var(--f-ink);
}

.tl-note.is-done .tl-note__amount {
  color: var(--f-sage);
}

.tl-note.is-wait .tl-note__amount {
  color: var(--f-amber);
}

.tl-split {
  margin: 0.5rem 0 0.375rem;
}

.tl-split__bar {
  height: 0.375rem;
  overflow: hidden;
  background: var(--f-amber-soft);
  border-radius: 999px;
}

.tl-split__bar i {
  display: block;
  height: 100%;
  background: #3b9067;
  border-radius: inherit;
}

.tl-split dl {
  display: flex;
  gap: 1rem;
  justify-content: space-between;
  margin: 0.375rem 0 0;
}

.tl-split dl > div:last-child {
  text-align: end;
}

.tl-split dt {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.tl-split dd {
  margin: 0;
  font-size: 1.0625rem;
  font-weight: 700;
  line-height: 1.3;
  letter-spacing: -0.01em;
}

.tl-split dd.is-in {
  color: var(--f-sage);
}

.tl-split dd.is-missing {
  color: var(--f-amber);
}

.tl-note__detail {
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.tl-note__time {
  flex: 0 0 auto;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.tl-note__see {
  position: relative;
  flex: 0 0 auto;
  padding: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.4;
  color: var(--f-accent);
  background: none;
  border: 0;
  border-radius: 0.25rem;
}

/* A comfortable target around a short word */
.tl-note__see::after {
  position: absolute;
  inset: -0.75rem -0.875rem;
  content: '';
}

.tl-note__see:hover {
  text-decoration: underline;
  text-underline-offset: 2px;
}

.tl-note__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.625rem;
}
</style>

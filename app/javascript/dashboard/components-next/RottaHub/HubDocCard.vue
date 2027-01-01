<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import RottaHubAPI from 'dashboard/api/rottaHub';
import HubSeal from './HubSeal.vue';
import OutsideSignature from './OutsideSignature.vue';
import {
  docName,
  docStateText,
  roleName,
  signerText,
  signerTone,
} from './hubText';
import {
  formatHubPhone,
  hubDayLabel,
  hubTimeLabel,
  hubTone,
  hubWrongNumber,
} from 'dashboard/helper/rottaHubTrail';

// One document out for signature: who signed, how long is left and what can
// be done about it (remind, download, cancel).
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  doc: { type: Object, required: true },
  docKey: { type: String, required: true },
  // The guide opens "O cliente assinou por fora" with an invented PDF.
  outsideSample: { type: Object, default: null },
});

const { t } = useI18n();
const tone = computed(() => hubTone(props.doc.state));
const name = computed(() => docName(t, props.docKey, true));
const signers = computed(() =>
  props.doc.state === 'missing' ? [] : props.doc.signers || []
);
const signedCount = computed(
  () => signers.value.filter(signer => signer.status === 'signed').length
);
const missing = computed(() =>
  signers.value.filter(signer => !['signed', 'refused'].includes(signer.status))
);

const wrongNumber = computed(() =>
  hubWrongNumber(props.doc, props.contact?.phone_number)
);
const isWaiting = computed(() =>
  Boolean(props.doc.can_remind && props.doc.envelope_id)
);
// A reminder would go to the same wrong number again: cancel and re-send.
const canRemind = computed(() => isWaiting.value && !wrongNumber.value);
const canDownload = computed(() =>
  Boolean(props.doc.envelope_id && props.doc.state !== 'archived')
);
const isSigned = computed(() => props.doc.state === 'signed');

// Sent → deadline as a line that fills with the days.
const DAY = 86_400_000;
const term = computed(() => {
  const sent = Date.parse(props.doc.sent_at || '');
  const deadline = Date.parse(props.doc.deadline_at || '');
  if (!isWaiting.value || !sent || !deadline || deadline <= sent) return null;
  const left = Math.ceil((deadline - Date.now()) / DAY);
  let text = t('ROTTA_HUB.DOC_CARD.DAYS_LEFT', { count: left }, left);
  if (left <= 0) text = t('ROTTA_HUB.DOC_CARD.LAST_HOURS');
  return {
    share: Math.min(Math.max((Date.now() - sent) / (deadline - sent), 0.04), 1),
    text,
    urgent: left <= 1,
  };
});

const reminder = ref(null);
const loadReminder = async () => {
  reminder.value = null;
  const { envelope_id: envelopeId } = props.doc;
  if (!isWaiting.value || !props.contact?.id) return;
  try {
    const { data } = await RottaHubAPI.lastReminder(
      props.contact.id,
      envelopeId
    );
    if (props.doc.envelope_id === envelopeId) reminder.value = data?.reminder;
  } catch (error) {
    // Only a detail: the button works without it.
  }
};
watch(() => props.doc.envelope_id, loadReminder, { immediate: true });
const reminderText = computed(() => {
  if (!reminder.value?.at) return '';
  return t(
    reminder.value.agent
      ? 'ROTTA_HUB.DOC_CARD.LAST_REMINDER_BY'
      : 'ROTTA_HUB.DOC_CARD.LAST_REMINDER',
    {
      day: hubDayLabel(reminder.value.at),
      time: hubTimeLabel(reminder.value.at),
      agent: reminder.value.agent,
    }
  );
});
const remindTarget = computed(() =>
  missing.value.length === 1
    ? t(
        missing.value[0].role === 'driver'
          ? 'ROTTA_HUB.DOC_CARD.TO_DRIVER'
          : 'ROTTA_HUB.DOC_CARD.TO_CUSTOMER'
      )
    : t('ROTTA_HUB.DOC_CARD.TO_ALL')
);

// The reminder reaches people's WhatsApp: the first click only arms it.
const ARMED_MS = 6000;
const GUARD_MS = 350;
const armed = ref(false);
const reminding = ref(false);
let armedAt = 0;
let armedTimer = null;
const disarm = () => {
  clearTimeout(armedTimer);
  armed.value = false;
};
const sendReminder = async () => {
  if (!canRemind.value || reminding.value) return;
  if (!armed.value) {
    armed.value = true;
    armedAt = Date.now();
    armedTimer = setTimeout(disarm, ARMED_MS);
    return;
  }
  if (Date.now() - armedAt < GUARD_MS) return;
  disarm();
  reminding.value = true;
  try {
    const { data } = await RottaHubAPI.remind(
      props.contact.id,
      props.doc.envelope_id
    );
    reminder.value = data?.reminder || { at: new Date().toISOString() };
    useAlert(t('ROTTA_HUB.DIALOG.REMINDED'));
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.DIALOG.REMIND_FAILED')
    );
  } finally {
    reminding.value = false;
  }
};

const cancelAsk = ref(false);
const canceling = ref(false);
const cancelDocument = async () => {
  if (!isWaiting.value || canceling.value) return;
  canceling.value = true;
  try {
    await RottaHubAPI.cancelDocument(props.contact.id, props.doc.envelope_id);
    cancelAsk.value = false;
    useAlert(t('ROTTA_HUB.DIALOG.CANCELED', { doc: name.value }));
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.DIALOG.CANCEL_FAILED')
    );
  } finally {
    canceling.value = false;
  }
};

const blobError = async error => {
  try {
    const text = await error?.response?.data?.text?.();
    return JSON.parse(text || '{}').error || '';
  } catch (parseError) {
    return '';
  }
};
const downloading = ref('');
const download = async kind => {
  if (!canDownload.value || downloading.value) return;
  downloading.value = kind;
  try {
    const response = await RottaHubAPI.downloadDocument(
      props.contact.id,
      props.doc.envelope_id,
      kind
    );
    const header = response.headers?.['content-disposition'] || '';
    const file =
      header.match(/filename="?([^";]+)"?/)?.[1] || `${props.docKey}.pdf`;
    const url = URL.createObjectURL(response.data);
    const link = document.createElement('a');
    link.href = url;
    link.download = file;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
  } catch (error) {
    useAlert((await blobError(error)) || t('ROTTA_HUB.DIALOG.DOWNLOAD_FAILED'));
  } finally {
    downloading.value = '';
  }
};

watch(
  () => [props.docKey, props.doc.envelope_id].join(),
  () => {
    cancelAsk.value = false;
    disarm();
  }
);
onBeforeUnmount(disarm);

const SIGNER_ICON = { driver: 'i-lucide-truck', customer: 'i-lucide-user' };
</script>

<template>
  <section class="hub-doc" :class="`is-${tone}`">
    <header class="hub-doc__head">
      <span class="hub-doc__sheet" aria-hidden="true">
        <span class="hub-doc__lines" />
        <HubSeal :state="doc.state" size="md" class="hub-doc__seal" />
      </span>
      <div class="min-w-0 flex-1">
        <p class="hub-doc__name">{{ name }}</p>
        <p class="hub-doc__state">{{ docStateText(t, doc) }}</p>
      </div>
      <span v-if="signers.length" class="hub-doc__count">
        <strong>{{ signedCount }}/{{ signers.length }}</strong>
        <small>
          {{ t('ROTTA_HUB.DOC_CARD.SIGNATURES', signers.length) }}
        </small>
      </span>
    </header>

    <p v-if="doc.state === 'missing'" class="hub-doc__hint">
      {{ t('ROTTA_HUB.DIALOG.MISSING') }}
    </p>

    <ul v-if="signers.length" class="hub-doc__list">
      <li v-for="signer in signers" :key="signer.role">
        <span
          class="hub-doc__tile"
          :class="`is-${signer.role}`"
          aria-hidden="true"
        >
          <span
            class="size-4"
            :class="SIGNER_ICON[signer.role] || SIGNER_ICON.customer"
          />
        </span>
        <span class="hub-doc__who">
          <span>{{ roleName(t, signer.role) }}</span>
          <small v-if="formatHubPhone(signer.phone)">
            {{ formatHubPhone(signer.phone) }}
          </small>
        </span>
        <span
          class="hub-doc__pill"
          :class="`is-${signerTone(signer.status, doc)}`"
        >
          {{ signerText(t, signer, doc) }}
        </span>
      </li>
    </ul>

    <div v-if="wrongNumber" role="alert" class="hub-doc__alert">
      <span
        class="i-lucide-phone-off mt-0.5 size-4 shrink-0"
        aria-hidden="true"
      />
      <span class="min-w-0 break-words">
        {{ t('ROTTA_HUB.DIALOG.WRONG_NUMBER', wrongNumber) }}
      </span>
    </div>

    <div
      v-if="term"
      class="hub-doc__term"
      :class="{ 'is-urgent': term.urgent }"
    >
      <p>
        <span>
          {{ t('ROTTA_HUB.META.SENT', { day: hubDayLabel(doc.sent_at) }) }}
        </span>
        <strong>{{ term.text }}</strong>
        <span>
          {{
            t('ROTTA_HUB.META.DEADLINE', { day: hubDayLabel(doc.deadline_at) })
          }}
        </span>
      </p>
      <span class="hub-doc__track" aria-hidden="true">
        <span :style="{ transform: `scaleX(${term.share})` }" />
      </span>
    </div>
    <div
      v-else-if="isSigned && doc.sent_at && doc.done_at"
      class="hub-doc__term is-done"
    >
      <p>
        <span>
          {{ t('ROTTA_HUB.META.SENT', { day: hubDayLabel(doc.sent_at) }) }}
        </span>
        <strong>
          {{
            t('ROTTA_HUB.META.DONE', {
              day: hubDayLabel(doc.done_at),
              time: hubTimeLabel(doc.done_at),
            })
          }}
        </strong>
      </p>
      <span class="hub-doc__track" aria-hidden="true"><span /></span>
    </div>
    <p v-else-if="doc.sent_at" class="hub-doc__hint">
      {{ t('ROTTA_HUB.META.SENT', { day: hubDayLabel(doc.sent_at) }) }}
    </p>

    <div v-if="canRemind" class="hub-doc__remind">
      <button
        type="button"
        class="hub-doc__main"
        :class="{ 'is-armed': armed }"
        :disabled="reminding"
        @click="sendReminder"
        @blur="disarm"
      >
        <span
          class="size-4"
          :class="
            reminding
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : 'i-lucide-bell-ring'
          "
          aria-hidden="true"
        />
        <span aria-live="polite">
          {{
            armed
              ? t('ROTTA_HUB.DOC_CARD.REMIND_SURE', { target: remindTarget })
              : t('ROTTA_HUB.DOC_CARD.REMIND')
          }}
        </span>
      </button>
      <p class="hub-doc__hint">
        {{
          reminderText ||
          t('ROTTA_HUB.DOC_CARD.REMIND_HINT', { target: remindTarget })
        }}
      </p>
    </div>

    <OutsideSignature
      v-if="docKey === 'contract'"
      :contact="contact"
      :doc="doc"
      :sample="outsideSample"
    />

    <div v-if="canDownload || isWaiting" class="hub-doc__actions">
      <button
        v-if="
          canDownload && isSigned && (!doc.outside || doc.outside.message_id)
        "
        type="button"
        class="hub-doc__btn is-good"
        :disabled="Boolean(downloading)"
        @click="download('signed')"
      >
        <span class="i-lucide-file-check-2 size-4" aria-hidden="true" />
        {{ t('ROTTA_HUB.DIALOG.DOWNLOAD_SIGNED') }}
      </button>
      <button
        v-if="canDownload"
        type="button"
        class="hub-doc__btn"
        :disabled="Boolean(downloading)"
        @click="download('original')"
      >
        <span
          class="size-4"
          :class="
            downloading === 'original'
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : 'i-lucide-file-down'
          "
          aria-hidden="true"
        />
        {{ t('ROTTA_HUB.DIALOG.DOWNLOAD_ORIGINAL') }}
      </button>
      <button
        v-if="isWaiting && !cancelAsk"
        type="button"
        class="hub-doc__btn is-danger"
        @click="cancelAsk = true"
      >
        {{ t('ROTTA_HUB.DIALOG.CANCEL_SEND') }}
      </button>
    </div>

    <div
      v-if="isWaiting && cancelAsk"
      role="alertdialog"
      aria-labelledby="hub-cancel-ask"
      aria-describedby="hub-cancel-detail"
      class="hub-doc__cancel"
    >
      <p id="hub-cancel-ask">
        <strong>{{ t('ROTTA_HUB.DIALOG.CANCEL_ASK') }}</strong>
      </p>
      <p id="hub-cancel-detail">{{ t('ROTTA_HUB.DIALOG.CANCEL_DETAIL') }}</p>
      <div class="hub-doc__actions justify-end">
        <button
          type="button"
          class="hub-doc__btn"
          :disabled="canceling"
          @click="cancelAsk = false"
        >
          {{ t('ROTTA_HUB.DIALOG.CANCEL_KEEP') }}
        </button>
        <button
          type="button"
          class="hub-doc__btn is-danger-solid"
          :disabled="canceling"
          @click="cancelDocument"
        >
          {{ t('ROTTA_HUB.DIALOG.CANCEL_CONFIRM') }}
        </button>
      </div>
    </div>
  </section>
</template>

<style scoped>
.hub-doc {
  --d-tone: 125 116 104;

  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  min-width: 0;
  padding: 1rem;
  background: linear-gradient(
    180deg,
    rgb(var(--d-tone) / 0.13),
    rgb(var(--d-tone) / 0.05) 7rem
  );
  border-radius: 1rem;
  box-shadow: inset 0 0 0 1px rgb(var(--d-tone) / 0.16);
}

.hub-doc.is-signed,
.hub-doc.is-partial {
  --d-tone: 59 147 103;
}

.hub-doc.is-waiting {
  --d-tone: 201 139 34;
}

.hub-doc.is-alert {
  --d-tone: 191 74 66;
}

.hub-doc__head {
  display: flex;
  align-items: center;
  gap: 0.875rem;
}

/* A small sheet of paper with the seal stamped on its corner. */
.hub-doc__sheet {
  position: relative;
  flex: 0 0 auto;
  width: 2.375rem;
  height: 3rem;
  background: #fffdf9;
  border-radius: 0.375rem 0.75rem 0.375rem 0.375rem;
  box-shadow:
    0 0 0 0.5px rgb(60 45 30 / 0.18),
    0 3px 8px rgb(60 45 30 / 0.14);
}

.hub-doc__lines {
  position: absolute;
  inset: 0.625rem 0.5rem auto;
  height: 1.125rem;
  background: repeating-linear-gradient(
    to bottom,
    rgb(60 45 30 / 0.22) 0 2px,
    transparent 2px 6px
  );
}

.hub-doc__seal {
  position: absolute !important;
  right: -0.375rem;
  bottom: -0.25rem;
}

.hub-doc__name {
  margin: 0;
  font-size: 1rem;
  font-weight: 650;
  letter-spacing: -0.01em;
  @apply text-n-slate-12;
}

.hub-doc__state {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.35;
  @apply text-n-slate-11;
}

.hub-doc__count {
  flex: 0 0 auto;
  text-align: end;
}

.hub-doc__count strong {
  display: block;
  font-size: 1.25rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  line-height: 1.1;
  letter-spacing: -0.02em;
  @apply text-n-slate-12;
}

.hub-doc__count small,
.hub-doc__hint {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
  @apply text-n-slate-11;
}

.hub-doc__list {
  padding: 0;
  margin: 0;
  overflow: hidden;
  list-style: none;
  @apply bg-n-solid-1;
  border-radius: 0.75rem;
  box-shadow: 0 0 0 0.5px rgb(var(--slate-12) / 0.12);
}

.hub-doc__list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.375rem 0.625rem;
  min-height: 3rem;
  padding: 0.5rem 0.625rem;
}

.hub-doc__list li + li {
  border-top: 1px solid rgb(var(--slate-12) / 0.08);
}

.hub-doc__tile {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #a59786, #857767);
  border-radius: 0.5rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.hub-doc__tile.is-driver {
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #c57a50),
    var(--rotta-accent-bottom, #a45730)
  );
}

.hub-doc__who {
  flex: 1 1 auto;
  min-width: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.hub-doc__who small {
  display: block;
  font-size: 0.75rem;
  font-weight: 400;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-11;
}

.hub-doc__pill {
  padding: 0.2rem 0.55rem;
  font-size: 0.6875rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-11 bg-n-alpha-2;
  border-radius: 999px;
}

.hub-doc__pill.is-signed {
  color: #22694a;
  background: rgb(59 147 103 / 0.16);
}

.hub-doc__pill.is-waiting {
  color: #82560f;
  background: rgb(201 139 34 / 0.17);
}

.hub-doc__pill.is-alert {
  color: #9a3f37;
  background: rgb(191 74 66 / 0.14);
}

.hub-doc__alert {
  display: flex;
  gap: 0.5rem;
  padding: 0.75rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: #9a3f37;
  background: rgb(191 74 66 / 0.12);
  border-radius: 0.75rem;
}

.hub-doc__term p {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 0.5rem;
  margin: 0 0 0.375rem;
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-11;
}

.hub-doc__term p > * {
  white-space: nowrap;
}

@media (max-width: 26rem) {
  .hub-doc__term p {
    font-size: 0.6875rem;
  }
}

.hub-doc__term strong {
  font-weight: 650;
  @apply text-n-slate-12;
}

.hub-doc__term.is-urgent strong {
  color: #9a3f37;
}

.hub-doc__track {
  display: block;
  height: 0.3125rem;
  overflow: hidden;
  background: rgb(var(--d-tone) / 0.2);
  border-radius: 999px;
}

.hub-doc__track span {
  display: block;
  height: 100%;
  background: rgb(var(--d-tone));
  border-radius: inherit;
  transform-origin: left center;
}

.hub-doc__term.is-urgent .hub-doc__track span {
  background: #bf4a42;
}

.hub-doc__remind {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
}

.hub-doc__remind .hub-doc__hint {
  text-align: center;
}

.hub-doc__main,
.hub-doc__btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 0.4rem;
  min-height: 2.125rem;
  padding: 0.3rem 0.8rem;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.2;
  @apply text-n-slate-12;
  background: rgb(var(--slate-12) / 0.07);
  border: 0;
  border-radius: 999px;
  transition:
    filter 150ms ease,
    transform 120ms cubic-bezier(0.23, 1, 0.32, 1);
}

.hub-doc__main {
  width: 100%;
  min-height: 2.625rem;
  font-size: 0.875rem;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border-radius: 0.8rem;
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.22),
    0 1px 3px rgb(110 55 25 / 0.3);
}

.hub-doc__main.is-armed {
  background: linear-gradient(180deg, #41946c, #2f7a57);
}

.hub-doc__main:active:not(:disabled),
.hub-doc__btn:active:not(:disabled) {
  transform: scale(0.98);
}

.hub-doc__main:disabled,
.hub-doc__btn:disabled {
  opacity: 0.55;
}

@media (hover: hover) and (pointer: fine) {
  .hub-doc__main:hover:not(:disabled),
  .hub-doc__btn:hover:not(:disabled) {
    filter: brightness(0.95);
  }
}

.hub-doc__main:focus-visible,
.hub-doc__btn:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.hub-doc__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.hub-doc__btn.is-good {
  color: #fff;
  background: linear-gradient(180deg, #41946c, #2f7a57);
}

.hub-doc__btn.is-danger {
  margin-inline-start: auto;
  color: #a5443b;
  background: transparent;
}

.hub-doc__btn.is-danger-solid {
  color: #fff;
  background: linear-gradient(180deg, #cb5a50, #b0443b);
}

.hub-doc__cancel {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0.75rem;
  background: rgb(191 74 66 / 0.11);
  border-radius: 0.75rem;
}

.hub-doc__cancel p {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
  @apply text-n-slate-12;
}

.hub-doc__cancel strong {
  font-size: 0.8125rem;
}

:global(.dark .hub-doc__sheet) {
  background: #efe8dc;
}

:global(.dark .hub-doc__pill.is-signed) {
  color: #8fd8b3;
}

:global(.dark .hub-doc__pill.is-waiting) {
  color: #efc67d;
}

:global(.dark .hub-doc__pill.is-alert),
:global(.dark .hub-doc__alert),
:global(.dark .hub-doc__term.is-urgent strong),
:global(.dark .hub-doc__btn.is-danger) {
  color: #eea59d;
}

@media (prefers-reduced-motion: reduce) {
  .hub-doc__main,
  .hub-doc__btn {
    transition: none;
  }
}
</style>

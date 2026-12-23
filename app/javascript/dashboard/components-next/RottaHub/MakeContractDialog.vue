<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters } from 'dashboard/composables/store';
import { notifyClosedLabels } from 'dashboard/helper/rottaClosedLabels';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { reserveHubWindow } from 'dashboard/helper/rottaHubTrail';
import { contractDocuments } from './makeContract';

// "Fazer contrato" on a client's document: first the AI reads the whole
// conversation with deep reasoning and audits each value (addresses, dates,
// pickup window, value, items); the pop-up shows each one green (confirmed),
// yellow (check) or red (missing). Then the server opens the contract draft in
// the hub and sends the document to the hub's reader. The hub tab is reserved
// on the click so the browser allows it.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  messageId: { type: [Number, String], required: true },
  attachments: { type: Array, default: () => [] },
});
const emit = defineEmits(['close']);

const { t } = useI18n();
const getters = useStoreGetters();
const dialogRef = ref(null);
const creating = ref(false);
const documents = computed(() => contractDocuments(props.attachments));
const POLL_MS = 2500;
const MAX_WAIT_MS = 5 * 60 * 1000;
const checking = ref(true);
const checkFailed = ref(false);
const partial = ref(false);
const rows = ref([]);
const elapsed = ref(0);
let alive = true;
let pollTimer = null;
let clock = null;

const STATUS_ICON = {
  ok: 'i-lucide-circle-check',
  check: 'i-lucide-circle-alert',
  missing: 'i-lucide-circle-x',
};

const counts = computed(() =>
  rows.value.reduce(
    (total, row) => ({ ...total, [row.status]: (total[row.status] || 0) + 1 }),
    { ok: 0, check: 0, missing: 0 }
  )
);

const formatDate = value => {
  const match = String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})/);
  return match ? `${match[3]}/${match[2]}/${match[1]}` : value;
};

const rowValue = row => {
  if (!row.value) return '';
  if (row.key === 'items') return '';
  if (row.key === 'services' && row.list?.length) return '';
  if (/_date$/.test(row.key)) return formatDate(row.value);
  return row.value;
};

const rowNote = row => {
  if (row.note === 'count')
    return t('ROTTA_HUB.CONTRACT.NOTES.count', { n: row.value });
  if (row.note === 'several')
    return t('ROTTA_HUB.CONTRACT.NOTES.several', {
      others: (row.others || []).join(' · '),
    });
  if (row.key === 'collection_window' && row.note === 'none')
    return t('ROTTA_HUB.CONTRACT.NOTES.window_none');
  return row.note ? t(`ROTTA_HUB.CONTRACT.NOTES.${row.note}`) : '';
};

const finishCheck = () => {
  checking.value = false;
  clearInterval(clock);
};

const poll = async (jobId, startedAt) => {
  if (!alive) return;
  try {
    const { data } = await RottaHubAPI.contractCheck(jobId);
    if (!alive) return;
    if (data.status === 'done') {
      rows.value = data.result?.fields || [];
      partial.value = Boolean(data.result?.partial);
      finishCheck();
      return;
    }
    if (data.status === 'failed' || Date.now() - startedAt > MAX_WAIT_MS) {
      checkFailed.value = true;
      finishCheck();
      return;
    }
  } catch (error) {
    checkFailed.value = true;
    finishCheck();
    return;
  }
  pollTimer = setTimeout(() => poll(jobId, startedAt), POLL_MS);
};

const startCheck = async () => {
  const startedAt = Date.now();
  clock = setInterval(() => {
    elapsed.value = Math.round((Date.now() - startedAt) / 1000);
  }, 1000);
  try {
    const { data } = await RottaHubAPI.contractPreview(
      props.conversationId,
      props.messageId
    );
    poll(data.job_id, startedAt);
  } catch (error) {
    checkFailed.value = true;
    finishCheck();
  }
};

const fileSize = bytes => {
  const size = Number(bytes) || 0;
  if (size >= 1024 * 1024)
    return `${(size / 1024 / 1024).toFixed(1).replace('.', ',')} MB`;
  return `${Math.max(1, Math.round(size / 1024))} KB`;
};

onMounted(() => {
  dialogRef.value?.open();
  startCheck();
});

onBeforeUnmount(() => {
  alive = false;
  clearTimeout(pollTimer);
  clearInterval(clock);
});

const close = () => {
  if (creating.value) return;
  dialogRef.value?.close();
};

const confirm = async (skipWait = false) => {
  if (creating.value || (checking.value && skipWait !== true)) return;
  alive = false;
  clearTimeout(pollTimer);
  finishCheck();
  creating.value = true;
  const hubWindow = reserveHubWindow();
  hubWindow.progress?.({
    title: t('ROTTA_HUB.CONTRACT.PROGRESS_TITLE'),
    message: t('ROTTA_HUB.CONTRACT.PROGRESS_MESSAGE'),
    steps: [
      t('ROTTA_HUB.CONTRACT.STEP_CHAT'),
      t('ROTTA_HUB.CONTRACT.STEP_OPEN'),
      t('ROTTA_HUB.CONTRACT.STEP_READ'),
      t('ROTTA_HUB.CONTRACT.STEP_DATES'),
    ],
    step: 0,
  });
  try {
    const { data } = await RottaHubAPI.createContractDraft(
      props.conversationId,
      props.messageId
    );
    hubWindow.go(data.url);
    if (data.labels?.status === 'sem_data')
      useAlert(t('ROTTA_HUB.CONTRACT.LABEL_WAITS'));
    else notifyClosedLabels(data.labels, getters['labels/getLabels'].value);
    creating.value = false;
    dialogRef.value?.close();
  } catch (error) {
    hubWindow.release();
    creating.value = false;
    useAlert(error?.response?.data?.error || t('ROTTA_HUB.CONTRACT.FAILED'));
  }
};
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('ROTTA_HUB.CONTRACT.TITLE')"
    :description="t('ROTTA_HUB.CONTRACT.DESCRIPTION')"
    width="md"
    @close="emit('close')"
    @confirm="confirm"
  >
    <div class="flex flex-col gap-4">
      <ul class="m-0 flex list-none flex-col gap-2 p-0">
        <li
          v-for="document in documents"
          :key="document.id"
          class="make-contract__file flex items-center gap-3 rounded-lg px-3 py-2"
        >
          <span
            :class="document.isPdf ? 'i-lucide-file-text' : 'i-lucide-image'"
            class="make-contract__file-icon size-4 flex-shrink-0"
            aria-hidden="true"
          />
          <span class="min-w-0 flex-1 truncate text-sm text-n-slate-12">
            {{ document.name }}
          </span>
          <span class="flex-shrink-0 text-xs text-n-slate-11">
            {{ fileSize(document.size) }}
          </span>
        </li>
      </ul>
      <section aria-live="polite">
        <p class="mb-2 text-sm font-medium text-n-slate-12">
          {{ t('ROTTA_HUB.CONTRACT.CHECK_LABEL') }}
        </p>
        <div
          v-if="checking"
          class="make-contract__reading flex items-center gap-3 rounded-lg px-3 py-3"
        >
          <span
            class="i-lucide-loader-circle size-4 flex-shrink-0 motion-safe:animate-spin"
            aria-hidden="true"
          />
          <span class="min-w-0 flex-1 text-sm text-n-slate-11">
            {{ t('ROTTA_HUB.CONTRACT.CHECK_READING') }}
          </span>
          <span class="flex-shrink-0 text-xs tabular-nums text-n-slate-10">
            {{ t('ROTTA_HUB.CONTRACT.CHECK_ELAPSED', { s: elapsed }) }}
          </span>
        </div>
        <p
          v-else-if="checkFailed"
          class="make-contract__row is-check m-0 rounded-lg px-3 py-2 text-sm"
        >
          {{ t('ROTTA_HUB.CONTRACT.CHECK_FAILED') }}
        </p>
        <template v-else>
          <p v-if="partial" class="mb-2 text-xs text-n-slate-11">
            {{ t('ROTTA_HUB.CONTRACT.CHECK_PARTIAL') }}
          </p>
          <ul
            class="make-contract__rows m-0 flex list-none flex-col gap-1.5 p-0"
          >
            <li
              v-for="row in rows"
              :key="row.key"
              class="make-contract__row flex items-start gap-2.5 rounded-lg px-3 py-2"
              :class="`is-${row.status}`"
            >
              <span
                :class="STATUS_ICON[row.status]"
                class="make-contract__status-icon mt-0.5 size-4 flex-shrink-0"
                aria-hidden="true"
              />
              <span class="min-w-0 flex-1">
                <span class="flex items-baseline justify-between gap-2">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t(`ROTTA_HUB.CONTRACT.ROWS.${row.key}`) }}
                  </span>
                  <span class="make-contract__badge flex-shrink-0 text-xs">
                    {{ t(`ROTTA_HUB.CONTRACT.STATUS.${row.status}`) }}
                  </span>
                </span>
                <span
                  v-if="rowValue(row)"
                  class="block break-words text-sm text-n-slate-12"
                >
                  {{ rowValue(row) }}
                </span>
                <span class="block text-xs text-n-slate-11">
                  {{ rowNote(row) }}
                </span>
                <span
                  v-if="row.reason"
                  class="block text-xs italic text-n-slate-11"
                >
                  {{ t('ROTTA_HUB.CONTRACT.AI_SAYS', { reason: row.reason }) }}
                </span>
                <ul
                  v-if="row.key === 'services' && row.list?.length"
                  class="make-contract__services m-0 mt-1 list-none p-0 text-xs text-n-slate-12"
                >
                  <li v-for="(line, index) in row.list" :key="index">
                    {{ line }}
                  </li>
                </ul>
                <details v-else-if="row.list?.length" class="mt-1 text-xs">
                  <summary class="cursor-pointer text-n-slate-11">
                    {{ t('ROTTA_HUB.CONTRACT.SHOW_ITEMS') }}
                  </summary>
                  <ul class="m-0 mt-1 list-none p-0 text-n-slate-12">
                    <li v-for="(line, index) in row.list" :key="index">
                      {{ line }}
                    </li>
                  </ul>
                </details>
              </span>
            </li>
          </ul>
          <p class="mb-0 mt-2 text-xs text-n-slate-11">
            {{
              t('ROTTA_HUB.CONTRACT.CHECK_SUMMARY', {
                ok: counts.ok,
                check: counts.check,
                missing: counts.missing,
              })
            }}
          </p>
        </template>
      </section>
      <p class="mb-0 text-xs text-n-slate-11">
        {{
          creating
            ? t('ROTTA_HUB.CONTRACT.WORKING')
            : t('ROTTA_HUB.CONTRACT.SAFE')
        }}
      </p>
      <p class="m-0 flex items-start gap-2 text-xs text-n-slate-11">
        <span
          class="i-lucide-tag mt-px size-3.5 flex-shrink-0"
          aria-hidden="true"
        />
        <span>{{ t('ROTTA_HUB.CONTRACT.LABEL_NOTE') }}</span>
      </p>
    </div>
    <template #footer>
      <div class="flex w-full flex-wrap items-center justify-between gap-3">
        <button
          v-if="checking"
          type="button"
          class="make-contract__skip w-full border-0 bg-transparent p-1 text-xs font-medium"
          :disabled="creating"
          @click="confirm(true)"
        >
          {{ t('ROTTA_HUB.CONTRACT.SKIP_WAIT') }}
        </button>
        <button
          type="button"
          class="make-contract__cancel flex-1 rounded-lg px-3 py-2 text-sm font-medium"
          :disabled="creating"
          @click="close"
        >
          {{ t('ROTTA_HUB.DIALOG.STAY') }}
        </button>
        <button
          type="submit"
          class="make-contract__confirm flex flex-1 items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold"
          :disabled="creating || checking"
          :aria-busy="creating || checking"
        >
          <span
            :class="
              creating || checking
                ? 'i-lucide-loader-circle animate-spin'
                : 'i-lucide-file-signature'
            "
            class="size-4"
            aria-hidden="true"
          />
          {{
            creating
              ? t('ROTTA_HUB.CONTRACT.PREPARING')
              : t('ROTTA_HUB.CONTRACT.CONFIRM')
          }}
        </button>
      </div>
    </template>
  </Dialog>
</template>

<style scoped>
.make-contract__file {
  background: rgb(var(--rotta-accent-rgb, 234 88 12) / 0.06);
  box-shadow: inset 0 0 0 1px rgb(var(--rotta-accent-rgb, 234 88 12) / 0.22);
}
.make-contract__file-icon {
  color: var(--rotta-accent-ink, #ea580c);
}
.make-contract__rows {
  /* the buttons stay on screen: the list scrolls, not the window */
  max-height: min(48vh, 30rem);
  overflow-y: auto;
  overscroll-behavior: contain;
}
.make-contract__reading {
  background: rgb(var(--slate-3));
}
.make-contract__row {
  --tone: 63 138 90;
  background: rgb(var(--tone) / 0.08);
  box-shadow: inset 3px 0 0 rgb(var(--tone));
}
.make-contract__row.is-check {
  --tone: 196 138 28;
}
.make-contract__row.is-missing {
  --tone: 181 71 61;
}
.make-contract__status-icon,
.make-contract__badge {
  color: rgb(var(--tone));
}
.make-contract__badge {
  font-weight: 600;
}
.make-contract__skip {
  color: rgb(var(--slate-11));
  text-decoration: underline;
  text-underline-offset: 2px;
}
.make-contract__skip:hover:not(:disabled) {
  color: rgb(var(--slate-12));
}
.make-contract__skip:focus-visible {
  outline: 2px solid var(--rotta-accent, #ea580c);
  outline-offset: 2px;
  border-radius: 6px;
}
.make-contract__cancel {
  @apply bg-n-alpha-2 text-n-slate-12 outline-none transition-colors;
}
.make-contract__cancel:hover:not(:disabled) {
  @apply bg-n-alpha-3;
}
.make-contract__confirm {
  background: var(--rotta-accent, #ea580c);
  color: #fff;
  box-shadow:
    0 1px 0 rgb(255 255 255 / 0.25) inset,
    0 6px 16px -6px rgb(var(--rotta-accent-rgb, 234 88 12) / 0.65);
  transition:
    background-color 150ms ease,
    box-shadow 150ms ease;
}
.make-contract__confirm:hover:not(:disabled) {
  background: var(--rotta-accent-bottom, #c2410c);
}
.make-contract__cancel:focus-visible,
.make-contract__confirm:focus-visible {
  outline: 2px solid var(--rotta-accent, #ea580c);
  outline-offset: 2px;
}
.make-contract__confirm:disabled,
.make-contract__cancel:disabled {
  cursor: wait;
  opacity: 0.75;
}
</style>

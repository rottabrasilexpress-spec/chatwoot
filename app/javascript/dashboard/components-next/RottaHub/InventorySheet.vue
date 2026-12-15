<script setup>
import { computed, nextTick, onBeforeUnmount, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { hubDayLabel, reserveHubWindow } from 'dashboard/helper/rottaHubTrail';
import {
  ACCEPTED_TYPES,
  DOC_SLOTS,
  MAX_FILES,
  SLOT_FIELDS,
  fileSize,
  formatCpf,
  formatDate,
  formatWhatsapp,
  newSessionId,
  prepareDocument,
  whatsappDigits,
  whatsappIssue,
} from './inventoryDocs';

// "Inventário" on a closed client: the agent drops the driver's CNH, vehicle
// document and ANTT card, each one is read as soon as it lands, and the hub
// opens the freight's inventory already filled. It only closes through the X,
// and asks first when something would be lost.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const dialogRef = ref(null);
const fileInput = ref(null);
const phoneInput = ref(null);
const freight = ref(null);
const session = ref('');
const docs = ref([]);
const phone = ref('');
const phoneTouched = ref(false);
const reuse = ref(null); // null = not answered, true / false
const phoneKept = ref(null);
const confirmClose = ref(false);
const shaking = ref(false);
const dragDepth = ref(0);
const dragSlot = ref('');
const pickSlot = ref('');
const sending = ref(false);
const sendError = ref('');
const notice = ref('');
let pollers = [];
let alive = false;
let sequence = 0;
// The phone the registry filled belongs to that driver only.
const phoneFromMatch = ref(false);

// Another CNH means another driver: the answers about the previous one go.
const forgetDriver = () => {
  reuse.value = null;
  phoneKept.value = null;
  if (phoneFromMatch.value) {
    phone.value = '';
    phoneTouched.value = false;
    phoneFromMatch.value = false;
  }
};

const SLOT_META = {
  cnh: { icon: 'i-lucide-id-card', tile: 'bg-[#0a84ff]' },
  crlv: { icon: 'i-lucide-truck', tile: 'bg-[#ff9f0a]' },
  rntrc: { icon: 'i-lucide-badge-check', tile: 'bg-[#30d158]' },
};

const slotDoc = slot =>
  docs.value.find(doc => doc.slot === slot && doc.status === 'done');
const loose = computed(() =>
  docs.value.filter(doc => doc.status !== 'done' || !doc.slot)
);
const reading = computed(() =>
  docs.value.some(doc => ['preparing', 'reading'].includes(doc.status))
);
const room = computed(() => MAX_FILES - docs.value.length);
const isTouch =
  typeof window !== 'undefined' &&
  window.matchMedia?.('(hover: none) and (pointer: coarse)').matches;
const match = computed(() => slotDoc('cnh')?.result?.match || null);
const usingMatch = computed(() => Boolean(match.value && reuse.value));

const clientName = computed(() => props.contact?.name || '');
const subtitle = computed(() => {
  const day = hubDayLabel(freight.value?.collection_date);
  return day
    ? t('ROTTA_HUB.INVENTORY.SUBTITLE', { name: clientName.value, day })
    : clientName.value;
});

const issue = computed(() =>
  whatsappIssue(phone.value, props.contact?.phone_number)
);
const phoneMessage = computed(() => {
  if (!issue.value) return t('ROTTA_HUB.INVENTORY.PHONE.OK');
  if (issue.value === 'EMPTY' && !phoneTouched.value)
    return t('ROTTA_HUB.INVENTORY.PHONE.HINT');
  return t(`ROTTA_HUB.INVENTORY.PHONE.${issue.value}`);
});
const phoneError = computed(
  () =>
    Boolean(issue.value) &&
    (phoneTouched.value || issue.value === 'SAME_AS_CLIENT')
);

const fieldValue = (key, value) => {
  if (!value) return '';
  if (key === 'driverValidity') return formatDate(value);
  if (key === 'driverDocument') return formatCpf(value);
  return value;
};
const fieldsOf = slot => {
  const fields = slotDoc(slot)?.result?.fields || {};
  return SLOT_FIELDS[slot]
    .map(key => ({ key, value: fieldValue(key, fields[key]) }))
    .filter(item => item.value);
};

const slotFilled = slot =>
  Boolean(slotDoc(slot)) ||
  (usingMatch.value &&
    SLOT_FIELDS[slot].some(key => match.value.record?.[key]));

const checklist = computed(() => [
  ...DOC_SLOTS.map(slot => ({
    key: slot,
    label: t(`ROTTA_HUB.INVENTORY.SLOTS.${slot.toUpperCase()}.SHORT`),
    done: slotFilled(slot),
  })),
  {
    key: 'phone',
    label: t('ROTTA_HUB.INVENTORY.CHECK_PHONE'),
    done: !issue.value,
  },
]);

const missingOptional = computed(() =>
  ['crlv', 'rntrc'].filter(slot => !slotFilled(slot))
);
const canSend = computed(
  () =>
    !sending.value &&
    !reading.value &&
    slotFilled('cnh') &&
    !match.value?.blocked &&
    !issue.value &&
    !(match.value && reuse.value === null)
);
const blocker = computed(() => {
  if (reading.value) return t('ROTTA_HUB.INVENTORY.BLOCK.READING');
  if (!slotFilled('cnh')) return t('ROTTA_HUB.INVENTORY.BLOCK.CNH');
  if (match.value?.blocked) return t('ROTTA_HUB.INVENTORY.BLOCK.BLOCKED');
  if (match.value && reuse.value === null)
    return t('ROTTA_HUB.INVENTORY.BLOCK.MATCH');
  if (issue.value) return t('ROTTA_HUB.INVENTORY.BLOCK.PHONE');
  if (missingOptional.value.length) {
    return t('ROTTA_HUB.INVENTORY.BLOCK.OPTIONAL', {
      docs: missingOptional.value
        .map(slot => t(`ROTTA_HUB.INVENTORY.SLOTS.${slot.toUpperCase()}.SHORT`))
        .join(t('ROTTA_HUB.INVENTORY.AND')),
    });
  }
  return t('ROTTA_HUB.INVENTORY.BLOCK.READY');
});

const dirty = computed(
  () => docs.value.length > 0 || Boolean(phone.value.trim())
);

const reset = () => {
  pollers.forEach(clearTimeout);
  pollers = [];
  docs.value = [];
  phone.value = '';
  phoneTouched.value = false;
  phoneFromMatch.value = false;
  reuse.value = null;
  phoneKept.value = null;
  confirmClose.value = false;
  sending.value = false;
  sendError.value = '';
  notice.value = '';
  dragDepth.value = 0;
  dragSlot.value = '';
};

const open = nextFreight => {
  reset();
  alive = true;
  freight.value = nextFreight;
  session.value = newSessionId();
  dialogRef.value?.showModal();
};

const shut = () => {
  alive = false;
  reset();
  dialogRef.value?.close();
};

// The browser may still close the dialog on its own (a second Esc, the
// Android back button): put it back unless the agent chose to close it.
const onNativeClose = () => {
  if (alive) dialogRef.value?.showModal();
};

const askClose = () => {
  if (sending.value) return;
  if (!dirty.value) shut();
  else confirmClose.value = true;
};

// A click on the dim area does not close: the sheet nudges to show it is
// still there, and only the X closes it.
const nudge = () => {
  shaking.value = false;
  nextTick(() => {
    shaking.value = true;
  });
};
const onDialogClick = event => {
  if (event.target === dialogRef.value) nudge();
};

const FILE_ERRORS = [
  'HEIC',
  'TYPE',
  'PDF_TOO_BIG',
  'IMAGE_TOO_BIG',
  'IMAGE_UNREADABLE',
];
const errorText = code => {
  return FILE_ERRORS.includes(code)
    ? t(`ROTTA_HUB.INVENTORY.ERRORS.${code}`)
    : code || t('ROTTA_HUB.INVENTORY.ERRORS.READ');
};

// Two files of the same kind: the one dropped last wins, whichever read
// finishes first.
const place = doc => {
  const previous = docs.value.find(
    other => other !== doc && other.slot === doc.slot && other.status === 'done'
  );
  if (previous && previous.seq > doc.seq) {
    docs.value = docs.value.filter(other => other !== doc);
    return;
  }
  if (previous) {
    docs.value = docs.value.filter(other => other !== previous);
    notice.value = t('ROTTA_HUB.INVENTORY.REPLACED', {
      doc: t(`ROTTA_HUB.INVENTORY.SLOTS.${doc.slot.toUpperCase()}.SHORT`),
    });
  }
  if (doc.slot === 'cnh') forgetDriver();
};

const poll = (doc, jobId, startedAt) => {
  const timer = setTimeout(async () => {
    if (!alive || !docs.value.includes(doc)) return;
    try {
      const { data } = await RottaHubAPI.driverDocument(jobId);
      if (!alive || !docs.value.includes(doc)) return;
      if (data.status === 'done') {
        const result = data.result || {};
        doc.status = 'done';
        doc.moved = Boolean(result.moved);
        doc.slot = result.type;
        doc.result = result;
        doc.name = result.file?.name || doc.name;
        place(doc);
      } else if (data.status === 'failed') {
        doc.status = 'error';
        doc.error = data.error;
      } else if (Date.now() - startedAt > 150000) {
        doc.status = 'error';
        doc.error = t('ROTTA_HUB.INVENTORY.ERRORS.SLOW');
      } else {
        poll(doc, jobId, startedAt);
      }
    } catch (error) {
      // A network blip or a busy server: the read may still finish.
      const final = error?.response?.status === 404;
      if (!final && Date.now() - startedAt <= 150000) {
        poll(doc, jobId, startedAt);
        return;
      }
      doc.status = 'error';
      doc.error = error?.response?.data?.error;
    }
  }, 1200);
  pollers.push(timer);
};

const readDoc = async doc => {
  doc.status = 'preparing';
  doc.error = '';
  doc.retryable = true;
  try {
    const prepared = await prepareDocument(doc.file);
    if (!alive || !docs.value.includes(doc)) return;
    // A small picture of the document itself, so the agent sees what was read.
    const preview = prepared.pages?.[0];
    doc.thumb = preview
      ? `data:${preview.mimeType};base64,${preview.data}`
      : `data:${prepared.file.content_type};base64,${prepared.file.data}`;
    doc.status = 'reading';
    const { data } = await RottaHubAPI.readDriverDocument({
      contact_id: props.contact.id,
      freight_id: freight.value.id,
      session: session.value,
      slot: doc.wanted || 'auto',
      ...prepared,
    });
    poll(doc, data.job_id, Date.now());
  } catch (error) {
    doc.status = 'error';
    doc.error = error?.response?.data?.error || error?.message;
    // A HEIC photo or an oversized file fails the same way every time.
    doc.retryable = !FILE_ERRORS.includes(error?.message);
  }
};

const addFiles = (fileList, wanted = '') => {
  notice.value = '';
  const files = Array.from(fileList || []);
  if (!files.length) return;
  if (files.length > room.value) {
    notice.value = t('ROTTA_HUB.INVENTORY.TOO_MANY', { count: MAX_FILES });
  }
  files.slice(0, Math.max(room.value, 0)).forEach(file => {
    const doc = reactive({
      id: `${Date.now()}-${Math.random().toString(16).slice(2)}`,
      file,
      name: file.name,
      size: file.size,
      wanted: files.length === 1 ? wanted : '',
      slot: '',
      status: 'preparing',
      result: null,
      error: '',
      retryable: true,
      moved: false,
      seq: (sequence += 1),
      thumb: '',
    });
    docs.value.push(doc);
    readDoc(doc);
  });
};

const removeDoc = doc => {
  docs.value = docs.value.filter(other => other !== doc);
  if (doc.slot === 'cnh') forgetDriver();
};

const choose = (slot = '') => {
  pickSlot.value = slot;
  fileInput.value.value = '';
  fileInput.value.click();
};
const onPicked = event => addFiles(event.target.files, pickSlot.value);

const onDragEnter = () => {
  dragDepth.value += 1;
};
const onDragLeave = () => {
  dragDepth.value = Math.max(0, dragDepth.value - 1);
  if (!dragDepth.value) dragSlot.value = '';
};
const onDrop = (event, slot = '') => {
  dragDepth.value = 0;
  dragSlot.value = '';
  addFiles(event.dataTransfer?.files, slot);
};

const useRegistered = answer => {
  reuse.value = answer;
  if (!answer) return;
  const known = whatsappDigits(match.value.phone);
  if (!known) {
    phoneKept.value = false;
    return;
  }
  phoneKept.value = null;
};
const keepPhone = answer => {
  phoneKept.value = answer;
  if (answer) {
    phone.value = formatWhatsapp(match.value.phone);
    phoneTouched.value = true;
    phoneFromMatch.value = true;
  } else {
    phone.value = '';
    phoneFromMatch.value = false;
    nextTick(() => phoneInput.value?.focus());
  }
};

const onPhoneInput = event => {
  phoneFromMatch.value = false;
  phone.value = formatWhatsapp(event.target.value);
};

const driverPayload = () => {
  const driver = usingMatch.value ? { ...match.value.record } : {};
  DOC_SLOTS.forEach(slot => {
    Object.assign(driver, slotDoc(slot)?.result?.fields || {});
  });
  driver.driverPhone = whatsappDigits(phone.value);
  return driver;
};

const send = async () => {
  if (!canSend.value) return;
  sending.value = true;
  sendError.value = '';
  const hubWindow = reserveHubWindow();
  hubWindow.progress?.({
    title: t('ROTTA_HUB.INVENTORY.PROGRESS_TITLE'),
    message: t('ROTTA_HUB.INVENTORY.PROGRESS_MESSAGE'),
    steps: [
      t('ROTTA_HUB.INVENTORY.STEP_SEND'),
      t('ROTTA_HUB.INVENTORY.STEP_OPEN'),
      t('ROTTA_HUB.INVENTORY.STEP_CHECK'),
    ],
    step: 0,
  });
  try {
    const { data } = await RottaHubAPI.createInventoryDraft({
      contact_id: props.contact.id,
      freight_id: freight.value.id,
      session: session.value,
      driver: driverPayload(),
      driver_id: usingMatch.value ? match.value.id : null,
      files: DOC_SLOTS.filter(slot => slotDoc(slot)).map(slot => ({
        ...slotDoc(slot).result.file,
        type: slot,
      })),
    });
    hubWindow.go(data.url);
    shut();
  } catch (error) {
    hubWindow.release();
    sending.value = false;
    sendError.value =
      error?.response?.data?.error || t('ROTTA_HUB.INVENTORY.ERRORS.SEND');
  }
};

const docStatus = doc => {
  if (doc.status === 'preparing') return t('ROTTA_HUB.INVENTORY.PREPARING');
  if (doc.status === 'reading') return t('ROTTA_HUB.INVENTORY.READING');
  if (doc.status === 'error') return errorText(doc.error);
  return '';
};

const initials = name =>
  String(name || '')
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(part => part[0])
    .join('');

onBeforeUnmount(() => {
  alive = false;
  pollers.forEach(clearTimeout);
});

defineExpose({ open });
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialogRef"
      class="inv-sheet m-0 h-full max-h-none w-full max-w-none bg-transparent p-0 sm:m-auto sm:h-auto"
      :aria-label="t('ROTTA_HUB.INVENTORY.TITLE')"
      @cancel.prevent="askClose"
      @keydown.esc.prevent="askClose"
      @close="onNativeClose"
      @click="onDialogClick"
      @dragover.prevent
      @drop.prevent
    >
      <div
        class="inv-panel flex flex-col overflow-hidden bg-[#f2f2f7] text-n-slate-12 shadow-2xl dark:bg-[#1c1c1e]"
        :class="{ 'inv-shake': shaking }"
        @animationend="shaking = false"
        @dragenter.prevent="onDragEnter"
        @dragover.prevent
        @dragleave.prevent="onDragLeave"
        @drop.prevent="onDrop($event)"
      >
        <div
          class="mx-auto mt-2 h-[5px] w-9 rounded-full bg-n-slate-7 sm:hidden"
          aria-hidden="true"
        />
        <header class="flex items-start gap-3 px-5 pb-3 pt-3 sm:pt-5">
          <div class="min-w-0 flex-1">
            <h2
              class="m-0 text-[22px] font-bold leading-7 tracking-[-0.02em] text-n-slate-12"
            >
              {{ t('ROTTA_HUB.INVENTORY.TITLE') }}
            </h2>
            <p class="m-0 mt-0.5 truncate text-[13px] text-n-slate-11">
              {{ subtitle }}
            </p>
            <ol
              class="m-0 mt-3 grid list-none grid-cols-4 gap-1.5 p-0"
              :aria-label="t('ROTTA_HUB.INVENTORY.CHECKLIST')"
            >
              <li v-for="item in checklist" :key="item.key" class="min-w-0">
                <span
                  class="block h-[3px] overflow-hidden rounded-full bg-n-alpha-3"
                  aria-hidden="true"
                >
                  <span
                    class="inv-fill block h-full rounded-full bg-[#30d158]"
                    :class="item.done ? 'scale-x-100' : 'scale-x-0'"
                  />
                </span>
                <span
                  class="mt-1 flex items-center gap-1 truncate text-[11px] font-medium transition-colors"
                  :class="item.done ? 'text-n-slate-12' : 'text-n-slate-10'"
                >
                  <span
                    v-if="item.done"
                    class="i-lucide-check size-3 shrink-0 text-[#30d158]"
                    aria-hidden="true"
                  />
                  {{ item.label }}
                  <span class="sr-only">{{
                    item.done
                      ? t('ROTTA_HUB.INVENTORY.DONE')
                      : t('ROTTA_HUB.INVENTORY.PENDING')
                  }}</span>
                </span>
              </li>
            </ol>
          </div>
          <button
            type="button"
            class="inv-press grid size-[30px] shrink-0 place-items-center rounded-full bg-n-alpha-2 text-n-slate-11 hover:bg-n-alpha-3 focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#0a84ff]"
            :aria-label="t('ROTTA_HUB.INVENTORY.CLOSE')"
            :disabled="sending"
            @click="askClose"
          >
            <span class="i-lucide-x size-4" aria-hidden="true" />
          </button>
        </header>

        <div class="min-h-0 flex-1 overflow-y-auto px-4 pb-4">
          <button
            v-if="!docs.length"
            type="button"
            class="inv-drop inv-press flex w-full flex-col items-center gap-2 rounded-[22px] border-[1.5px] border-dashed px-4 py-5 text-center transition-colors"
            :class="
              dragDepth && !dragSlot
                ? 'border-[#0a84ff] bg-[#0a84ff]/10'
                : 'border-n-slate-7 bg-white hover:border-n-slate-8 dark:bg-[#2c2c2e]'
            "
            @click="choose()"
          >
            <span
              class="grid size-11 place-items-center rounded-full bg-[#0a84ff]/10 text-[#0a84ff]"
              aria-hidden="true"
            >
              <span class="i-lucide-files size-5" />
            </span>
            <span class="text-[15px] font-semibold text-n-slate-12">
              {{
                isTouch
                  ? t('ROTTA_HUB.INVENTORY.DROP_TITLE_TOUCH')
                  : t('ROTTA_HUB.INVENTORY.DROP_TITLE')
              }}
            </span>
            <span class="max-w-sm text-[13px] leading-[18px] text-n-slate-11">
              {{
                isTouch
                  ? t('ROTTA_HUB.INVENTORY.DROP_TEXT_TOUCH', {
                      count: MAX_FILES,
                    })
                  : t('ROTTA_HUB.INVENTORY.DROP_TEXT', { count: MAX_FILES })
              }}
            </span>
          </button>
          <button
            v-else-if="room > 0"
            type="button"
            class="inv-press flex w-full items-center gap-3 rounded-[16px] border-[1.5px] border-dashed px-4 py-3 text-start transition-colors"
            :class="
              dragDepth && !dragSlot
                ? 'border-[#0a84ff] bg-[#0a84ff]/10'
                : 'border-n-slate-7 bg-white hover:border-n-slate-8 dark:bg-[#2c2c2e]'
            "
            @click="choose()"
          >
            <span
              class="i-lucide-plus size-5 shrink-0 text-[#0a84ff]"
              aria-hidden="true"
            />
            <span class="flex-1 text-[15px] text-[#0a84ff]">
              {{ t('ROTTA_HUB.INVENTORY.ADD_MORE') }}
            </span>
            <span class="text-[13px] tabular-nums text-n-slate-11">
              {{
                t('ROTTA_HUB.INVENTORY.COUNT', {
                  count: docs.length,
                  max: MAX_FILES,
                })
              }}
            </span>
          </button>
          <input
            ref="fileInput"
            type="file"
            class="hidden"
            multiple
            :accept="ACCEPTED_TYPES.join(',')"
            @change="onPicked"
          />

          <p
            v-if="notice"
            role="status"
            class="m-0 mt-2 px-2 text-[13px] text-n-amber-11"
          >
            {{ notice }}
          </p>

          <ul v-if="loose.length" class="m-0 mt-3 list-none space-y-2 p-0">
            <li
              v-for="doc in loose"
              :key="doc.id"
              class="flex items-center gap-3 rounded-2xl bg-white dark:bg-[#2c2c2e] px-3.5 py-3"
            >
              <span
                v-if="doc.status !== 'error'"
                class="i-lucide-loader-circle size-5 shrink-0 text-[#0a84ff] motion-safe:animate-spin"
                aria-hidden="true"
              />
              <span
                v-else
                class="i-lucide-circle-alert size-5 shrink-0 text-n-ruby-10"
                aria-hidden="true"
              />
              <span class="min-w-0 flex-1">
                <span class="block truncate text-[14px] text-n-slate-12">
                  {{ doc.name }}
                  <span class="text-n-slate-10"
                    >· {{ fileSize(doc.size) }}</span
                  >
                </span>
                <span
                  class="block text-[12px] leading-4"
                  :class="
                    doc.status === 'error'
                      ? 'text-n-ruby-11'
                      : 'text-n-slate-11'
                  "
                  role="status"
                >
                  {{ docStatus(doc) }}
                </span>
              </span>
              <button
                v-if="doc.status === 'error' && doc.retryable"
                type="button"
                class="inv-press rounded-full px-2.5 py-1 text-[13px] font-semibold text-[#0a84ff] hover:bg-[#0a84ff]/10"
                @click="readDoc(doc)"
              >
                {{ t('ROTTA_HUB.INVENTORY.RETRY') }}
              </button>
              <button
                type="button"
                class="inv-press grid size-7 place-items-center rounded-full text-n-slate-10 hover:bg-n-alpha-2"
                :aria-label="t('ROTTA_HUB.INVENTORY.REMOVE')"
                @click="removeDoc(doc)"
              >
                <span class="i-lucide-x size-4" aria-hidden="true" />
              </button>
            </li>
          </ul>

          <h3
            class="m-0 mb-1.5 mt-6 px-4 text-[13px] font-semibold text-n-slate-11"
          >
            {{ t('ROTTA_HUB.INVENTORY.DOCS_HEADING') }}
          </h3>
          <ul
            class="m-0 list-none divide-y divide-n-weak overflow-hidden rounded-[22px] bg-white dark:bg-[#2c2c2e] p-0"
          >
            <li
              v-for="slot in DOC_SLOTS"
              :key="slot"
              class="transition-colors"
              :class="dragSlot === slot ? 'bg-[#0a84ff]/10' : ''"
              @dragenter.prevent="dragSlot = slot"
              @dragover.prevent
              @drop.prevent.stop="onDrop($event, slot)"
            >
              <div class="flex items-center gap-3 px-4 py-3">
                <img
                  v-if="slotDoc(slot)?.thumb"
                  :src="slotDoc(slot).thumb"
                  alt=""
                  class="inv-pop size-10 shrink-0 rounded-[9px] object-cover shadow-sm ring-1 ring-black/5 dark:ring-white/10"
                />
                <span
                  v-else
                  class="grid size-10 shrink-0 place-items-center rounded-[9px] text-white"
                  :class="SLOT_META[slot].tile"
                  aria-hidden="true"
                >
                  <span :class="SLOT_META[slot].icon" class="size-5" />
                </span>
                <span class="min-w-0 flex-1">
                  <span class="block text-[15px] leading-5 text-n-slate-12">
                    {{
                      t(`ROTTA_HUB.INVENTORY.SLOTS.${slot.toUpperCase()}.TITLE`)
                    }}
                  </span>
                  <span
                    class="block truncate text-[12px] leading-4"
                    :class="
                      slotDoc(slot) ? 'text-n-teal-11' : 'text-n-slate-11'
                    "
                  >
                    <template v-if="slotDoc(slot)">
                      {{
                        slotDoc(slot).moved
                          ? t('ROTTA_HUB.INVENTORY.MOVED')
                          : t('ROTTA_HUB.INVENTORY.READ_OK')
                      }}
                      · {{ slotDoc(slot).name }}
                    </template>
                    <template v-else-if="slotFilled(slot)">
                      {{ t('ROTTA_HUB.INVENTORY.FROM_REGISTRY') }}
                    </template>
                    <template v-else>
                      {{
                        t(
                          `ROTTA_HUB.INVENTORY.SLOTS.${slot.toUpperCase()}.HINT`
                        )
                      }}
                    </template>
                  </span>
                </span>
                <span
                  v-if="slotDoc(slot)"
                  class="inv-pop i-lucide-circle-check size-[22px] shrink-0 text-[#30d158]"
                  aria-hidden="true"
                />
                <button
                  type="button"
                  class="inv-press shrink-0 rounded-full px-3 py-1 text-[13px] font-semibold text-[#0a84ff] hover:bg-[#0a84ff]/10 disabled:opacity-40"
                  :disabled="!slotDoc(slot) && room <= 0"
                  @click="
                    slotDoc(slot) ? removeDoc(slotDoc(slot)) : choose(slot)
                  "
                >
                  {{
                    slotDoc(slot)
                      ? t('ROTTA_HUB.INVENTORY.REMOVE')
                      : t('ROTTA_HUB.INVENTORY.ADD')
                  }}
                </button>
              </div>
              <dl
                v-if="fieldsOf(slot).length"
                class="m-0 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 px-4 pb-3 ps-[68px] text-[13px]"
              >
                <template v-for="field in fieldsOf(slot)" :key="field.key">
                  <dt class="text-n-slate-11">
                    {{ t(`ROTTA_HUB.INVENTORY.FIELDS.${field.key}`) }}
                  </dt>
                  <dd class="m-0 min-w-0 truncate font-medium tabular-nums">
                    {{ field.value }}
                  </dd>
                </template>
              </dl>
            </li>
          </ul>

          <section
            v-if="match"
            class="mt-4 rounded-[22px] bg-white dark:bg-[#2c2c2e] p-4"
            aria-live="polite"
          >
            <div class="flex items-center gap-3">
              <span
                class="grid size-11 shrink-0 place-items-center rounded-full bg-gradient-to-b from-[#5e5ce6] to-[#0a84ff] text-[15px] font-semibold text-white"
                aria-hidden="true"
              >
                {{ initials(match.name) }}
              </span>
              <span class="min-w-0 flex-1">
                <span class="block text-[13px] text-n-slate-11">
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.KNOWN') }}
                </span>
                <span class="block truncate text-[16px] font-semibold">
                  {{ match.name }}
                </span>
                <span class="block text-[13px] text-n-slate-11">
                  {{
                    t('ROTTA_HUB.INVENTORY.MATCH.TRIPS', {
                      count: match.trips,
                    })
                  }}<template v-if="match.clients.length">
                    · {{ match.clients.join(', ') }}</template
                  >
                </span>
              </span>
            </div>
            <p
              v-if="match.blocked"
              class="m-0 mt-3 rounded-xl bg-n-ruby-9/10 px-3 py-2 text-[13px] text-n-ruby-11"
            >
              {{
                t('ROTTA_HUB.INVENTORY.MATCH.BLOCKED', {
                  reason: match.block_reason,
                })
              }}
            </p>
            <template v-if="reuse === null">
              <p class="m-0 mt-3 text-[14px]">
                {{
                  t('ROTTA_HUB.INVENTORY.MATCH.QUESTION', { name: clientName })
                }}
              </p>
              <div class="mt-3 grid grid-cols-2 gap-2">
                <button
                  type="button"
                  class="inv-press rounded-xl bg-n-alpha-2 py-2.5 text-[15px] font-medium hover:bg-n-alpha-3"
                  @click="useRegistered(false)"
                >
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.NO') }}
                </button>
                <button
                  type="button"
                  class="inv-press rounded-xl bg-[#0a84ff] py-2.5 text-[15px] font-semibold text-white hover:bg-[#0077ed]"
                  @click="useRegistered(true)"
                >
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.YES') }}
                </button>
              </div>
            </template>
            <template v-else-if="reuse && phoneKept === null">
              <p class="m-0 mt-3 text-[14px]">
                {{
                  t('ROTTA_HUB.INVENTORY.MATCH.PHONE_QUESTION', {
                    phone: formatWhatsapp(match.phone),
                  })
                }}
              </p>
              <div class="mt-3 grid grid-cols-2 gap-2">
                <button
                  type="button"
                  class="inv-press rounded-xl bg-n-alpha-2 py-2.5 text-[15px] font-medium hover:bg-n-alpha-3"
                  @click="keepPhone(false)"
                >
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.PHONE_NEW') }}
                </button>
                <button
                  type="button"
                  class="inv-press rounded-xl bg-[#0a84ff] py-2.5 text-[15px] font-semibold text-white hover:bg-[#0077ed]"
                  @click="keepPhone(true)"
                >
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.PHONE_KEEP') }}
                </button>
              </div>
            </template>
            <p v-else class="m-0 mt-3 flex items-center gap-2 text-[13px]">
              <span
                class="size-4 shrink-0"
                :class="
                  reuse
                    ? 'i-lucide-link text-[#0a84ff]'
                    : 'i-lucide-user-plus text-n-slate-11'
                "
                aria-hidden="true"
              />
              <span class="flex-1 text-n-slate-11">
                {{
                  reuse
                    ? t('ROTTA_HUB.INVENTORY.MATCH.LINKED')
                    : t('ROTTA_HUB.INVENTORY.MATCH.NEW')
                }}
              </span>
              <button
                type="button"
                class="inv-press rounded-full px-2 py-0.5 text-[13px] font-semibold text-[#0a84ff]"
                @click="reuse = null"
              >
                {{ t('ROTTA_HUB.INVENTORY.MATCH.CHANGE') }}
              </button>
            </p>
          </section>

          <h3
            class="m-0 mb-1.5 mt-6 px-4 text-[13px] font-semibold text-n-slate-11"
          >
            {{ t('ROTTA_HUB.INVENTORY.PHONE.LABEL') }}
          </h3>
          <label
            class="flex items-center gap-2 rounded-[22px] bg-white dark:bg-[#2c2c2e] px-4 py-3 ring-inset transition-shadow focus-within:ring-2"
            :class="
              phoneError
                ? 'ring-2 ring-n-ruby-8'
                : 'focus-within:ring-[#0a84ff]'
            "
          >
            <span
              class="i-lucide-message-circle size-5 shrink-0 text-[#30d158]"
              aria-hidden="true"
            />
            <span class="text-[15px] text-n-slate-11">{{
              t('ROTTA_HUB.INVENTORY.PHONE.COUNTRY')
            }}</span>
            <input
              ref="phoneInput"
              :value="phone"
              type="tel"
              inputmode="tel"
              autocomplete="off"
              class="min-w-0 flex-1 ![font-family:inherit] !mb-0 !h-auto !border-0 !bg-transparent !p-0 text-[17px] tabular-nums text-n-slate-12 !shadow-none !outline-none placeholder:text-n-slate-9"
              :placeholder="t('ROTTA_HUB.INVENTORY.PHONE.PLACEHOLDER')"
              :aria-invalid="phoneError"
              aria-describedby="inv-phone-help"
              @input="onPhoneInput"
              @blur="phoneTouched = true"
            />
            <span
              v-if="!issue"
              class="i-lucide-circle-check size-5 shrink-0 text-[#30d158]"
              aria-hidden="true"
            />
          </label>
          <p
            id="inv-phone-help"
            class="m-0 mt-1.5 px-4 text-[12px] leading-4"
            :class="phoneError ? 'text-n-ruby-11' : 'text-n-slate-11'"
          >
            {{ phoneMessage }}
          </p>

          <p
            class="m-0 mt-5 flex items-start gap-2 px-4 text-[12px] leading-4 text-n-slate-11"
          >
            <span
              class="i-lucide-list-checks mt-px size-4 shrink-0"
              aria-hidden="true"
            />
            {{ t('ROTTA_HUB.INVENTORY.ITEMS_NOTE') }}
          </p>
        </div>

        <footer class="inv-footer border-t border-n-weak px-4 pb-4 pt-3">
          <p
            role="status"
            class="m-0 mb-2.5 text-center text-[12px] leading-4"
            :class="sendError ? 'text-n-ruby-11' : 'text-n-slate-11'"
          >
            {{ sendError || blocker }}
          </p>
          <button
            type="button"
            class="inv-press flex h-[50px] w-full items-center justify-center gap-2 rounded-[14px] bg-[#0a84ff] text-[17px] font-semibold text-white shadow-[0_8px_20px_-8px_rgb(10_132_255/0.6)] transition-opacity hover:bg-[#0077ed] disabled:opacity-40 disabled:shadow-none"
            :disabled="!canSend"
            :aria-busy="sending"
            @click="send"
          >
            <span
              v-if="sending"
              class="i-lucide-loader-circle size-5 motion-safe:animate-spin"
              aria-hidden="true"
            />
            {{
              sending
                ? t('ROTTA_HUB.INVENTORY.SENDING')
                : t('ROTTA_HUB.INVENTORY.CONFIRM')
            }}
          </button>
        </footer>

        <div
          v-if="dragDepth && !dragSlot"
          class="pointer-events-none absolute inset-0 grid place-items-center rounded-[inherit] bg-[#0a84ff]/10 ring-2 ring-inset ring-[#0a84ff]"
          aria-hidden="true"
        >
          <span
            class="rounded-full bg-[#0a84ff] px-4 py-2 text-[15px] font-semibold text-white shadow-lg"
          >
            {{ t('ROTTA_HUB.INVENTORY.DROP_HERE') }}
          </span>
        </div>

        <div
          v-if="confirmClose"
          class="absolute inset-0 z-10 grid place-items-center bg-[rgb(0_0_0/0.28)] p-6"
        >
          <div
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="inv-discard-title"
            aria-describedby="inv-discard-text"
            class="inv-alert w-full max-w-[270px] overflow-hidden rounded-[14px] bg-[rgb(242_242_247/0.94)] text-center shadow-2xl backdrop-blur-xl dark:bg-[rgb(44_44_46/0.94)]"
          >
            <div class="px-4 pb-4 pt-5">
              <h3 id="inv-discard-title" class="m-0 text-[17px] font-semibold">
                {{ t('ROTTA_HUB.INVENTORY.DISCARD.TITLE') }}
              </h3>
              <p
                id="inv-discard-text"
                class="m-0 mt-1 text-[13px] leading-[18px] text-n-slate-11"
              >
                {{ t('ROTTA_HUB.INVENTORY.DISCARD.TEXT') }}
              </p>
            </div>
            <button
              type="button"
              class="block w-full border-t border-[rgb(60_60_67/0.2)] py-3 dark:border-[rgb(84_84_88/0.6)] text-[17px] font-semibold text-[#0a84ff] hover:bg-n-alpha-1"
              @click="confirmClose = false"
            >
              {{ t('ROTTA_HUB.INVENTORY.DISCARD.KEEP') }}
            </button>
            <button
              type="button"
              class="block w-full border-t border-[rgb(60_60_67/0.2)] py-3 dark:border-[rgb(84_84_88/0.6)] text-[17px] text-[#ff3b30] hover:bg-n-alpha-1"
              @click="shut"
            >
              {{ t('ROTTA_HUB.INVENTORY.DISCARD.CONFIRM') }}
            </button>
          </div>
        </div>
      </div>
    </dialog>
  </Teleport>
</template>

<style scoped>
.inv-sheet[open] {
  display: flex;
  align-items: flex-end;
  justify-content: center;
}
.inv-sheet::backdrop {
  background: rgb(0 0 0 / 0.4);
  backdrop-filter: blur(2px);
}
.inv-panel {
  position: relative;
  width: 100%;
  max-height: 94dvh;
  border-radius: 22px 22px 0 0;
  animation: inv-rise 420ms cubic-bezier(0.32, 0.72, 0, 1);
}
.inv-footer {
  padding-bottom: max(1rem, env(safe-area-inset-bottom));
}
@media (min-width: 640px) {
  .inv-sheet[open] {
    align-items: center;
  }
  .inv-panel {
    width: min(560px, calc(100vw - 2rem));
    max-height: min(860px, calc(100dvh - 3rem));
    border-radius: 28px;
    animation-name: inv-pop;
    animation-duration: 320ms;
  }
}
.inv-press {
  transition:
    transform 120ms ease-out,
    background-color 150ms ease;
}
.inv-press:active:not(:disabled) {
  transform: scale(0.97);
}
.inv-shake {
  animation: inv-nudge 360ms cubic-bezier(0.36, 0.07, 0.19, 0.97);
}
.inv-fill {
  transform-origin: left;
  transition: transform 420ms cubic-bezier(0.32, 0.72, 0, 1);
}
.inv-pop {
  animation: inv-pop 320ms cubic-bezier(0.34, 1.56, 0.64, 1);
}
@keyframes inv-pop {
  from {
    opacity: 0;
    transform: scale(0.6);
  }
}
.inv-alert {
  animation: inv-alert 220ms cubic-bezier(0.32, 0.72, 0, 1);
}
@keyframes inv-rise {
  from {
    transform: translateY(100%);
  }
}
@keyframes inv-pop {
  from {
    opacity: 0;
    transform: scale(0.96) translateY(8px);
  }
}
@keyframes inv-alert {
  from {
    opacity: 0;
    transform: scale(1.12);
  }
}
@keyframes inv-nudge {
  20%,
  60% {
    transform: scale(1.012);
  }
  40%,
  80% {
    transform: scale(0.996);
  }
}
@media (prefers-reduced-motion: reduce) {
  .inv-panel,
  .inv-alert {
    animation: inv-fade 200ms ease;
  }
  .inv-shake,
  .inv-pop {
    animation: none;
  }
  .inv-fill {
    transition: none;
  }
  .inv-press:active:not(:disabled) {
    transform: none;
  }
}
@keyframes inv-fade {
  from {
    opacity: 0;
  }
}
</style>

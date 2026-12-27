<script setup>
import {
  computed,
  defineAsyncComponent,
  nextTick,
  onBeforeUnmount,
  reactive,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { hubReason, waitHubJob } from 'dashboard/helper/hubJob';
import { hubDayLabel, readHubTrail } from 'dashboard/helper/rottaHubTrail';
import InventoryContract from './InventoryContract.vue';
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

// "Inventário" on a closed client (label or contract sent): the agent drops the driver's CNH, vehicle
// document and ANTT card, each one is read as soon as it lands, and the driver
// goes to the freight on the hub; the document follows in its own window. It only closes through the X,
// and asks first when something would be lost.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});
// The driver is on the freight: the document can be checked and sent.
const emit = defineEmits(['done']);

// Loaded only when the sheet shows it.
const DriverGroupCard = defineAsyncComponent(
  () => import('./DriverGroupCard.vue')
);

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
// WhatsApp says whether the typed number has an account: { digits, status }.
const waCheck = ref({ digits: '', status: '', name: '' });
let waTimer = null;
// The driver the hub already has on this freight, and the "Desvincular" flow.
const linked = ref(null);
const linkedLoading = ref(false);
// Route, dates and items the contract registered on this freight in the hub.
const contract = ref(null);
const unlinkAsk = ref(false);
const unlinking = ref(false);
const unlinkError = ref('');
const linkedNotice = ref('');

// macOS window behaviour: traffic lights, drag by the title bar, zoom,
// minimise to a pill, overlay scrollbars and a sidebar that follows the
// section in view.
const minimized = ref(false);
const zoomed = ref(false);
const offset = reactive({ x: 0, y: 0 });
const scrolling = ref(false);
const activeSection = ref('cnh');
const flash = ref('');
const bodyRef = ref(null);
let scrollTimer = null;
let flashTimer = null;
// While the sidebar scrolls the content, the scroll does not move the
// selection back.
let navigating = false;
let navTimer = null;
let drag = null;

const windowStyle = computed(() =>
  zoomed.value || (!offset.x && !offset.y)
    ? null
    : { translate: `${offset.x}px ${offset.y}px` }
);

const restore = () => {
  minimized.value = false;
  dialogRef.value?.showModal();
};
const minimize = () => {
  if (sending.value) return;
  minimized.value = true;
  dialogRef.value?.close();
};
const toggleZoom = () => {
  zoomed.value = !zoomed.value;
  offset.x = 0;
  offset.y = 0;
};

const startDrag = event => {
  if (zoomed.value || event.button !== 0) return;
  if (event.target.closest('button, input, a, label')) return;
  const panel = event.currentTarget.closest('.inv-panel');
  if (!panel) return;
  drag = {
    rect: panel.getBoundingClientRect(),
    x: event.clientX,
    y: event.clientY,
    ox: offset.x,
    oy: offset.y,
  };
  event.currentTarget.setPointerCapture?.(event.pointerId);
};
const moveDrag = event => {
  if (!drag) return;
  const { rect } = drag;
  // The title bar never leaves the screen, like on the Mac.
  const left = Math.min(
    Math.max(rect.left + event.clientX - drag.x, 120 - rect.width),
    window.innerWidth - 120
  );
  const top = Math.min(
    Math.max(rect.top + event.clientY - drag.y, 8),
    window.innerHeight - 64
  );
  offset.x = drag.ox + left - rect.left;
  offset.y = drag.oy + top - rect.top;
};
const endDrag = () => {
  drag = null;
};

const onBodyScroll = () => {
  scrolling.value = true;
  clearTimeout(scrollTimer);
  scrollTimer = setTimeout(() => {
    scrolling.value = false;
  }, 900);
  const body = bodyRef.value;
  if (!body || navigating) return;
  const line = body.getBoundingClientRect().top + 96;
  let current = 'cnh';
  body.querySelectorAll('[data-section]').forEach(element => {
    if (element.getBoundingClientRect().top <= line)
      current = element.dataset.section;
  });
  if (body.scrollTop + body.clientHeight >= body.scrollHeight - 4)
    current = 'phone';
  activeSection.value = current;
};
const goTo = key => {
  const element = bodyRef.value?.querySelector(`[data-section="${key}"]`);
  if (!element) return;
  const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
  navigating = true;
  clearTimeout(navTimer);
  navTimer = setTimeout(() => {
    navigating = false;
  }, 800);
  element.scrollIntoView({
    behavior: still ? 'auto' : 'smooth',
    block: 'nearest',
  });
  activeSection.value = key;
  flash.value = key;
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => {
    flash.value = '';
  }, 900);
  if (key === 'phone')
    nextTick(() => phoneInput.value?.focus({ preventScroll: true }));
};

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
  cnh: { icon: 'i-lucide-id-card', tile: 'inv-tile-cnh' },
  crlv: { icon: 'i-lucide-truck', tile: 'inv-tile-crlv' },
  rntrc: { icon: 'i-lucide-badge-check', tile: 'inv-tile-rntrc' },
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
// Name for the WhatsApp group welcome: the CNH read, the registry or the hub.
const groupDriverName = computed(
  () =>
    slotDoc('cnh')?.result?.fields?.driverName ||
    match.value?.name ||
    linked.value?.driver?.name ||
    waCheck.value.name ||
    ''
);
const usingMatch = computed(() => Boolean(match.value && reuse.value));
// The number for the group: what was typed, else the one already registered
// for the same driver the group shows by name. Another CNH, or "é outro
// número", never falls back to the number of the previous driver.
const groupDriverPhone = computed(() => {
  if (phone.value.trim()) return phone.value;
  if (phoneKept.value === false) return '';
  if (slotDoc('cnh'))
    return reuse.value === false ? '' : String(match.value?.phone || '');
  return String(linked.value?.driver?.phone || '');
});

// The RNTRC on the free ANTT list (stored on the chat server), checked as
// soon as the number is read. Not found is shown as such, never as a block.
const ANTT_CATEGORY = {
  TAC: 'TAC_LABEL',
  ETC: 'ETC_LABEL',
  CTC: 'CTC_LABEL',
};
const anttRntrc = computed(() => {
  const read = slotDoc('rntrc')?.result?.fields?.driverRNTRC;
  const known = usingMatch.value ? match.value?.record?.driverRNTRC : '';
  return String(read || known || '').replace(/\D/g, '');
});
const antt = ref({ rntrc: '', state: '', data: null });
const checkAntt = async rntrc => {
  if (rntrc.length < 6) {
    antt.value = { rntrc: '', state: '', data: null };
    return;
  }
  antt.value = { rntrc, state: 'loading', data: null };
  try {
    const { data } = await RottaHubAPI.anttStatus(rntrc);
    if (antt.value.rntrc !== rntrc) return;
    const failed = !data || ['error', 'invalid'].includes(data.status);
    antt.value = { rntrc, state: failed ? 'error' : 'done', data };
  } catch {
    if (antt.value.rntrc === rntrc) {
      antt.value = { rntrc, state: 'error', data: null };
    }
  }
};
watch(anttRntrc, value => checkAntt(value), { immediate: true });
const anttView = computed(() => {
  const { state, data } = antt.value;
  if (!state) return null;
  if (state === 'loading') {
    return { tone: 'wait', title: t('ROTTA_HUB.INVENTORY.ANTT.LOADING') };
  }
  if (state === 'error') {
    return {
      tone: 'muted',
      icon: 'i-lucide-cloud-off',
      title: t('ROTTA_HUB.INVENTORY.ANTT.ERROR'),
      retry: true,
    };
  }
  const month = data.source || '';
  const source = month
    ? t(
        data.origin === 'api'
          ? 'ROTTA_HUB.INVENTORY.ANTT.SOURCE_API'
          : 'ROTTA_HUB.INVENTORY.ANTT.SOURCE_LIST',
        { month }
      )
    : '';
  if (data.status !== 'found') {
    const before = data.previous;
    return {
      tone: 'muted',
      icon: 'i-lucide-search-x',
      title: t('ROTTA_HUB.INVENTORY.ANTT.NOT_FOUND'),
      note: before
        ? t('ROTTA_HUB.INVENTORY.ANTT.PREVIOUS', {
            status: String(before.situacao || '').toLowerCase(),
            month: before.source,
          })
        : '',
      source,
    };
  }
  const status = data.situacao;
  let tone = 'muted';
  let title = t('ROTTA_HUB.INVENTORY.ANTT.OTHER', {
    status: status.charAt(0) + status.slice(1).toLowerCase(),
  });
  if (status === 'ATIVO') {
    tone = 'ok';
    title = t('ROTTA_HUB.INVENTORY.ANTT.ACTIVE');
  } else if (status === 'PENDENTE') {
    tone = 'warn';
    title = t('ROTTA_HUB.INVENTORY.ANTT.PENDING');
  }
  const category = ANTT_CATEGORY[data.categoria];
  const town = String(data.municipio || '')
    .toLowerCase()
    .replace(
      /(^|[\s'-])(\p{L})/gu,
      (_, sep, letter) => sep + letter.toUpperCase()
    )
    .replace(/\s(D[aeo]s?|E)\s/g, word => word.toLowerCase());
  const place = [town, data.uf].filter(Boolean).join('/');
  return {
    tone,
    icon: {
      ok: 'i-lucide-badge-check',
      warn: 'i-lucide-triangle-alert',
      muted: 'i-lucide-info',
    }[tone],
    title,
    holder: data.nome,
    detail: [
      category ? t(`ROTTA_HUB.INVENTORY.ANTT.${category}`) : data.categoria,
      place,
      data.desde
        ? t('ROTTA_HUB.INVENTORY.ANTT.SINCE', { date: data.desde })
        : '',
    ]
      .filter(Boolean)
      .join(' · '),
    note: tone === 'warn' ? t('ROTTA_HUB.INVENTORY.ANTT.PENDING_NOTE') : '',
    source,
  };
});

const clientName = computed(() => props.contact?.name || '');
// The freight as the trail has it now: a contract signed while the pop-up is
// open shows as signed at once.
const liveFreight = computed(
  () =>
    readHubTrail(props.contact)?.freights.find(
      item => item.id === freight.value?.id
    ) ||
    freight.value ||
    {}
);
const subtitle = computed(() => {
  const day = hubDayLabel(freight.value?.collection_date);
  return day
    ? t('ROTTA_HUB.INVENTORY.SUBTITLE', { name: clientName.value, day })
    : clientName.value;
});

const formatIssue = computed(() =>
  whatsappIssue(phone.value, props.contact?.phone_number)
);
const waStatus = computed(() => {
  const digits = whatsappDigits(phone.value);
  if (!digits || formatIssue.value) return '';
  return waCheck.value.digits === digits ? waCheck.value.status : 'checking';
});
// The format first, then WhatsApp: a number without an account cannot get
// the signing link; while it is being checked the send waits.
const issue = computed(() => {
  if (formatIssue.value) return formatIssue.value;
  if (waStatus.value === 'missing') return 'MISSING';
  if (waStatus.value === 'checking') return 'CHECKING';
  return '';
});
const phoneMessage = computed(() => {
  if (!issue.value) {
    if (waStatus.value === 'found') {
      return waCheck.value.name
        ? t('ROTTA_HUB.INVENTORY.PHONE.FOUND_NAME', {
            name: waCheck.value.name,
          })
        : t('ROTTA_HUB.INVENTORY.PHONE.FOUND');
    }
    if (waStatus.value === 'unknown')
      return t('ROTTA_HUB.INVENTORY.PHONE.UNKNOWN');
    return t('ROTTA_HUB.INVENTORY.PHONE.OK');
  }
  if (issue.value === 'EMPTY' && !phoneTouched.value)
    return t('ROTTA_HUB.INVENTORY.PHONE.HINT');
  return t(`ROTTA_HUB.INVENTORY.PHONE.${issue.value}`);
});
const phoneError = computed(
  () =>
    Boolean(issue.value) &&
    issue.value !== 'CHECKING' &&
    (phoneTouched.value ||
      issue.value === 'SAME_AS_CLIENT' ||
      issue.value === 'MISSING')
);

watch(
  () => (formatIssue.value ? '' : whatsappDigits(phone.value)),
  digits => {
    clearTimeout(waTimer);
    if (!digits || (waCheck.value.digits === digits && waCheck.value.status))
      return;
    waCheck.value = { digits, status: 'checking', name: '' };
    waTimer = setTimeout(async () => {
      let result = { status: 'unknown' };
      try {
        ({ data: result } = await RottaHubAPI.checkDriverWhatsapp(digits));
      } catch (error) {
        result = { status: 'unknown' };
      }
      if (waCheck.value.digits !== digits) return;
      const status = result?.status === 'invalid' ? 'missing' : result?.status;
      waCheck.value = {
        digits,
        status: ['found', 'missing'].includes(status) ? status : 'unknown',
        name: result?.name || '',
      };
    }, 450);
  }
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
  if (issue.value === 'CHECKING')
    return t('ROTTA_HUB.INVENTORY.BLOCK.CHECKING');
  if (issue.value === 'MISSING')
    return t('ROTTA_HUB.INVENTORY.BLOCK.NO_WHATSAPP');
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
  () =>
    docs.value.length > 0 ||
    (Boolean(phone.value.trim()) && !phoneFromMatch.value)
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
  clearTimeout(waTimer);
  waCheck.value = { digits: '', status: '', name: '' };
  linked.value = null;
  contract.value = null;
  linkedLoading.value = false;
  unlinkAsk.value = false;
  unlinking.value = false;
  unlinkError.value = '';
  linkedNotice.value = '';
  confirmClose.value = false;
  sending.value = false;
  sendError.value = '';
  notice.value = '';
  dragDepth.value = 0;
  dragSlot.value = '';
};

const open = nextFreight => {
  // Clicking Inventário again on the same freight brings the minimised
  // window back with everything still in it.
  if (minimized.value && nextFreight?.id === freight.value?.id) {
    restore();
    return;
  }
  minimized.value = false;
  zoomed.value = false;
  offset.x = 0;
  offset.y = 0;
  activeSection.value = 'cnh';
  reset();
  alive = true;
  freight.value = nextFreight;
  session.value = newSessionId();
  dialogRef.value?.showModal();
  // eslint-disable-next-line no-use-before-define
  loadLinked();
};

const shut = () => {
  alive = false;
  minimized.value = false;
  reset();
  dialogRef.value?.close();
};

// The browser may still close the dialog on its own (a second Esc, the
// Android back button): put it back unless the agent chose to close it.
const onNativeClose = () => {
  if (alive && !minimized.value) dialogRef.value?.showModal();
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

// The driver already on this freight in the hub. The pop-up works without it.
const loadLinked = async () => {
  const freightId = freight.value?.id;
  if (!freightId) return;
  linkedLoading.value = true;
  try {
    const { data } = await RottaHubAPI.freightDriver(
      props.contact.id,
      freightId
    );
    if (alive && freight.value?.id === freightId) {
      linked.value = data;
      contract.value = data?.contract || null;
      // Opened again with the driver already on the freight: his number comes
      // along, ready to be changed if a new CNH arrives.
      const known = whatsappDigits(data?.driver?.phone);
      if (known && !phone.value.trim() && !docs.value.length) {
        phone.value = formatWhatsapp(known);
        phoneFromMatch.value = true;
      }
    }
  } catch (error) {
    if (freight.value?.id === freightId) linked.value = null;
  } finally {
    if (freight.value?.id === freightId) linkedLoading.value = false;
  }
};

// "Desvincular": the driver leaves this freight only; the hub keeps his
// registration and his other freights.
const unlink = async () => {
  if (unlinking.value || !linked.value?.driver) return;
  const name = linked.value.driver.name;
  unlinking.value = true;
  unlinkError.value = '';
  try {
    await RottaHubAPI.unlinkFreightDriver(props.contact.id, freight.value.id);
    linked.value = { driver: null, files: 0 };
    if (phoneFromMatch.value && !slotDoc('cnh')) {
      phone.value = '';
      phoneFromMatch.value = false;
    }
    unlinkAsk.value = false;
    linkedNotice.value = t('ROTTA_HUB.INVENTORY.LINKED.DONE', { name });
  } catch (error) {
    unlinkError.value =
      error?.response?.data?.error || t('ROTTA_HUB.INVENTORY.LINKED.ERROR');
  } finally {
    unlinking.value = false;
  }
};

const monthYear = value => {
  const parts = String(value || '').match(/^(\d{4})-(\d{2})/);
  return parts ? `${parts[2]}/${parts[1]}` : '';
};

const linkedLine = computed(() => {
  const driver = linked.value?.driver;
  if (!driver) return '';
  return [
    driver.phone ? formatWhatsapp(driver.phone) : '',
    [driver.plate, driver.model].filter(Boolean).join(' '),
    t('ROTTA_HUB.INVENTORY.LINKED.TRIPS', driver.trips || 0),
  ]
    .filter(Boolean)
    .join(' · ');
});

// "Viagens com a Rotta" counts only freights the hub really has him on.
const matchLine = computed(() => {
  if (!match.value) return '';
  const since = monthYear(match.value.registered_at);
  return [
    match.value.trips
      ? t('ROTTA_HUB.INVENTORY.MATCH.TRIPS', { count: match.value.trips })
      : t('ROTTA_HUB.INVENTORY.MATCH.NO_TRIPS'),
    (match.value.clients || []).join(', '),
    since ? t('ROTTA_HUB.INVENTORY.MATCH.SINCE', { date: since }) : '',
  ]
    .filter(Boolean)
    .join(' · ');
});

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
  const mine = session.value;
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
    const { data: job } = await RottaHubAPI.documents(props.contact.id, {
      op: 'driver',
      draft_id: data.draft_id,
    });
    const saved = await waitHubJob(job.job_id);
    if (!alive || session.value !== mine) return;
    const freightId = freight.value.id;
    shut();
    emit('done', { freightId, contact: saved.contact });
  } catch (error) {
    if (!alive || session.value !== mine) return;
    sending.value = false;
    sendError.value = hubReason(error) || t('ROTTA_HUB.INVENTORY.ERRORS.SEND');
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
  clearTimeout(scrollTimer);
  clearTimeout(flashTimer);
  clearTimeout(navTimer);
  clearTimeout(waTimer);
  pollers.forEach(clearTimeout);
});

// Cmd/Ctrl + Enter goes on, like the default button of a Mac window.
const onKey = event => {
  if ((event.metaKey || event.ctrlKey) && event.key === 'Enter') {
    event.preventDefault();
    if (canSend.value) send();
  }
};

// Minimised with documents in it: opening another freight would lose them.
const isBusy = () => minimized.value && dirty.value;

defineExpose({ open, restore, isBusy });
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialogRef"
      class="inv-sheet m-0 h-full max-h-none w-full max-w-none bg-transparent p-0"
      :aria-label="t('ROTTA_HUB.INVENTORY.TITLE')"
      @cancel.prevent="askClose"
      @keydown.esc.prevent="askClose"
      @keydown="onKey"
      @close="onNativeClose"
      @click="onDialogClick"
      @dragover.prevent
      @drop.prevent
    >
      <div
        class="inv-panel"
        :class="{ 'inv-shake': shaking, 'is-zoomed': zoomed }"
        :style="windowStyle"
        @animationend="shaking = false"
        @dragenter.prevent="onDragEnter"
        @dragover.prevent
        @dragleave.prevent="onDragLeave"
        @drop.prevent="onDrop($event)"
      >
        <!-- Sidebar: traffic lights, client and the four steps -->
        <aside
          class="inv-side"
          @pointerdown="startDrag"
          @pointermove="moveDrag"
          @pointerup="endDrag"
          @pointercancel="endDrag"
          @dblclick.self="toggleZoom"
        >
          <div class="inv-lights" role="group">
            <button
              type="button"
              class="inv-light is-close"
              :aria-label="t('ROTTA_HUB.INVENTORY.CLOSE')"
              :title="t('ROTTA_HUB.INVENTORY.CLOSE')"
              :disabled="sending"
              @click="askClose"
            >
              <span class="i-lucide-x" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="inv-light is-min"
              :aria-label="t('ROTTA_HUB.INVENTORY.MINIMIZE')"
              :title="t('ROTTA_HUB.INVENTORY.MINIMIZE')"
              :disabled="sending"
              @click="minimize"
            >
              <span class="i-lucide-minus" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="inv-light is-zoom"
              :aria-label="t('ROTTA_HUB.INVENTORY.ZOOM')"
              :title="t('ROTTA_HUB.INVENTORY.ZOOM')"
              @click="toggleZoom"
            >
              <span
                :class="zoomed ? 'i-lucide-minimize-2' : 'i-lucide-maximize-2'"
                aria-hidden="true"
              />
            </button>
          </div>
          <button
            type="button"
            class="inv-mobile-close"
            :aria-label="t('ROTTA_HUB.INVENTORY.CLOSE')"
            :disabled="sending"
            @click="askClose"
          >
            <span class="i-lucide-x size-4" aria-hidden="true" />
          </button>

          <div class="inv-client">
            <span class="inv-avatar" aria-hidden="true">{{
              initials(clientName) || '·'
            }}</span>
            <span class="min-w-0">
              <span class="inv-client-name">{{ clientName }}</span>
              <span class="inv-client-sub">{{
                t('ROTTA_HUB.INVENTORY.TITLE')
              }}</span>
            </span>
          </div>

          <p class="inv-side-label">{{ t('ROTTA_HUB.INVENTORY.CHECKLIST') }}</p>
          <ol class="inv-steps">
            <li v-for="item in checklist" :key="item.key">
              <button
                type="button"
                class="inv-step"
                :class="{ 'is-active': activeSection === item.key }"
                :aria-current="activeSection === item.key ? 'step' : null"
                @click="goTo(item.key)"
              >
                <span
                  class="inv-step-icon"
                  :class="
                    item.key === 'phone'
                      ? 'i-lucide-message-circle'
                      : SLOT_META[item.key].icon
                  "
                  aria-hidden="true"
                />
                <span class="flex-1 truncate">{{ item.label }}</span>
                <span
                  class="inv-step-state"
                  :class="item.done ? 'is-done' : ''"
                  aria-hidden="true"
                >
                  <span v-if="item.done" class="i-lucide-check" />
                </span>
                <span class="sr-only">{{
                  item.done
                    ? t('ROTTA_HUB.INVENTORY.DONE')
                    : t('ROTTA_HUB.INVENTORY.PENDING')
                }}</span>
              </button>
            </li>
          </ol>

          <p class="inv-side-note">
            <span
              class="i-lucide-list-checks inv-note-icon"
              aria-hidden="true"
            />
            {{ t('ROTTA_HUB.INVENTORY.ITEMS_NOTE') }}
          </p>
        </aside>

        <!-- Content -->
        <section class="inv-main">
          <header
            class="inv-toolbar"
            @pointerdown="startDrag"
            @pointermove="moveDrag"
            @pointerup="endDrag"
            @pointercancel="endDrag"
            @dblclick.self="toggleZoom"
          >
            <div class="min-w-0 flex-1" @dblclick="toggleZoom">
              <h2 class="inv-title">{{ t('ROTTA_HUB.INVENTORY.TITLE') }}</h2>
              <p class="inv-subtitle">{{ subtitle }}</p>
            </div>
            <button
              v-if="room > 0"
              type="button"
              class="inv-btn is-glass"
              @click="choose()"
            >
              <span class="i-lucide-plus size-4" aria-hidden="true" />
              {{
                docs.length
                  ? t('ROTTA_HUB.INVENTORY.ADD_MORE')
                  : t('ROTTA_HUB.INVENTORY.ADD_DOCS')
              }}
              <span class="inv-count">{{
                t('ROTTA_HUB.INVENTORY.COUNT', {
                  count: docs.length,
                  max: MAX_FILES,
                })
              }}</span>
            </button>
          </header>
          <input
            ref="fileInput"
            type="file"
            class="hidden"
            multiple
            :accept="ACCEPTED_TYPES.join(',')"
            @change="onPicked"
          />

          <div
            ref="bodyRef"
            class="inv-body"
            :class="{ 'is-scrolling': scrolling }"
            @scroll.passive="onBodyScroll"
          >
            <InventoryContract
              :contract="contract"
              :freight="liveFreight"
              :loading="linkedLoading"
              @retry="loadLinked"
            />

            <p v-if="!docs.length" class="inv-lede">
              {{
                isTouch
                  ? t('ROTTA_HUB.INVENTORY.DROP_TEXT_TOUCH', {
                      count: MAX_FILES,
                    })
                  : t('ROTTA_HUB.INVENTORY.DROP_TEXT', { count: MAX_FILES })
              }}
            </p>

            <section
              v-if="linked?.driver || linkedLoading || linkedNotice"
              class="inv-group inv-linked"
              aria-live="polite"
            >
              <h3 class="inv-section-label">
                {{ t('ROTTA_HUB.INVENTORY.LINKED.LABEL') }}
              </h3>
              <p v-if="linkedLoading" class="inv-dim m-0 text-[13px]">
                {{ t('ROTTA_HUB.INVENTORY.LINKED.LOADING') }}
              </p>
              <template v-else-if="linked?.driver">
                <div class="flex flex-wrap items-center gap-3">
                  <span class="inv-avatar is-large" aria-hidden="true">
                    {{ initials(linked.driver.name) }}
                  </span>
                  <span class="min-w-0 flex-1 basis-56">
                    <span class="block truncate text-[15px] font-semibold">
                      {{ linked.driver.name }}
                    </span>
                    <span class="inv-dim block text-[12px]">{{
                      linkedLine
                    }}</span>
                    <span v-if="linked.files" class="inv-dim block text-[12px]">
                      {{ t('ROTTA_HUB.INVENTORY.LINKED.FILES', linked.files) }}
                    </span>
                  </span>
                  <button
                    v-if="!unlinkAsk"
                    type="button"
                    class="inv-btn is-danger is-small max-sm:w-full max-sm:justify-center"
                    @click="unlinkAsk = true"
                  >
                    <span class="i-lucide-unlink size-3.5" aria-hidden="true" />
                    {{ t('ROTTA_HUB.INVENTORY.LINKED.UNLINK') }}
                  </button>
                </div>
                <div v-if="unlinkAsk" class="inv-unlink-ask" role="alertdialog">
                  <p class="m-0 text-[13px] font-semibold">
                    {{
                      t('ROTTA_HUB.INVENTORY.LINKED.ASK', {
                        name: linked.driver.name,
                      })
                    }}
                  </p>
                  <p class="inv-dim m-0 mt-1 text-[12px]">
                    {{ t('ROTTA_HUB.INVENTORY.LINKED.ASK_DETAIL') }}
                  </p>
                  <p v-if="unlinkError" class="inv-alert-line" role="alert">
                    {{ unlinkError }}
                  </p>
                  <div class="inv-choice">
                    <button
                      type="button"
                      class="inv-btn is-glass"
                      :disabled="unlinking"
                      @click="unlinkAsk = false"
                    >
                      {{ t('ROTTA_HUB.INVENTORY.LINKED.CANCEL') }}
                    </button>
                    <button
                      type="button"
                      class="inv-btn is-danger"
                      :disabled="unlinking"
                      @click="unlink"
                    >
                      <span
                        v-if="unlinking"
                        class="i-lucide-loader-circle size-3.5 motion-safe:animate-spin"
                        aria-hidden="true"
                      />
                      {{ t('ROTTA_HUB.INVENTORY.LINKED.CONFIRM') }}
                    </button>
                  </div>
                </div>
              </template>
              <p
                v-else-if="linkedNotice"
                class="m-0 flex items-center gap-2 text-[13px]"
              >
                <span
                  class="i-lucide-circle-check inv-accent-2 size-4 shrink-0"
                  aria-hidden="true"
                />
                {{ linkedNotice }}
              </p>
            </section>

            <p v-if="notice" role="status" class="inv-notice">
              {{ notice }}
            </p>

            <ul v-if="loose.length" class="inv-loose">
              <li v-for="doc in loose" :key="doc.id" class="inv-row">
                <span
                  v-if="doc.status !== 'error'"
                  class="i-lucide-loader-circle inv-row-icon is-busy motion-safe:animate-spin"
                  aria-hidden="true"
                />
                <span
                  v-else
                  class="i-lucide-circle-alert inv-row-icon is-error"
                  aria-hidden="true"
                />
                <span class="min-w-0 flex-1">
                  <span class="inv-row-title">
                    {{ doc.name }}
                    <span class="inv-dim">· {{ fileSize(doc.size) }}</span>
                  </span>
                  <span
                    class="inv-row-sub"
                    :class="{ 'is-error': doc.status === 'error' }"
                    role="status"
                  >
                    {{ docStatus(doc) }}
                  </span>
                </span>
                <button
                  v-if="doc.status === 'error' && doc.retryable"
                  type="button"
                  class="inv-btn is-plain"
                  @click="readDoc(doc)"
                >
                  {{ t('ROTTA_HUB.INVENTORY.RETRY') }}
                </button>
                <button
                  type="button"
                  class="inv-icon-btn"
                  :aria-label="t('ROTTA_HUB.INVENTORY.REMOVE')"
                  @click="removeDoc(doc)"
                >
                  <span class="i-lucide-x size-4" aria-hidden="true" />
                </button>
              </li>
            </ul>

            <h3 class="inv-section-label">
              {{ t('ROTTA_HUB.INVENTORY.DOCS_HEADING') }}
            </h3>
            <ul class="inv-cards">
              <li
                v-for="slot in DOC_SLOTS"
                :key="slot"
                :data-section="slot"
                class="inv-card"
                :class="{
                  'is-target': dragSlot === slot,
                  'is-filled': slotDoc(slot),
                  'is-flash': flash === slot,
                }"
                @dragenter.prevent="dragSlot = slot"
                @dragover.prevent
                @drop.prevent.stop="onDrop($event, slot)"
              >
                <button
                  v-if="!slotDoc(slot)"
                  type="button"
                  class="inv-preview is-empty"
                  :disabled="room <= 0"
                  @click="choose(slot)"
                >
                  <span
                    class="inv-tile"
                    :class="SLOT_META[slot].tile"
                    aria-hidden="true"
                  >
                    <span :class="SLOT_META[slot].icon" class="size-6" />
                  </span>
                  <span class="inv-preview-hint">
                    {{
                      slotFilled(slot)
                        ? t('ROTTA_HUB.INVENTORY.FROM_REGISTRY')
                        : isTouch
                          ? t('ROTTA_HUB.INVENTORY.SLOT_DROP_TOUCH')
                          : t('ROTTA_HUB.INVENTORY.SLOT_DROP')
                    }}
                  </span>
                </button>
                <div v-else class="inv-preview">
                  <img
                    v-if="slotDoc(slot).thumb"
                    :src="slotDoc(slot).thumb"
                    alt=""
                    class="inv-thumb inv-appear"
                  />
                  <span
                    v-else
                    class="inv-tile"
                    :class="SLOT_META[slot].tile"
                    aria-hidden="true"
                  >
                    <span :class="SLOT_META[slot].icon" class="size-6" />
                  </span>
                  <span class="inv-badge inv-appear" aria-hidden="true">
                    <span class="i-lucide-check size-3.5" />
                  </span>
                  <button
                    type="button"
                    class="inv-remove"
                    :aria-label="t('ROTTA_HUB.INVENTORY.REMOVE')"
                    :title="t('ROTTA_HUB.INVENTORY.REMOVE')"
                    @click="removeDoc(slotDoc(slot))"
                  >
                    <span
                      class="i-lucide-trash-2 size-3.5"
                      aria-hidden="true"
                    />
                  </button>
                </div>

                <div class="inv-card-body">
                  <div class="flex items-start gap-2">
                    <span class="min-w-0 flex-1">
                      <span class="inv-card-title">{{
                        t(
                          `ROTTA_HUB.INVENTORY.SLOTS.${slot.toUpperCase()}.TITLE`
                        )
                      }}</span>
                      <span
                        class="inv-card-sub"
                        :class="{ 'is-ok': slotDoc(slot) }"
                      >
                        <template v-if="slotDoc(slot)">
                          {{
                            slotDoc(slot).moved
                              ? t('ROTTA_HUB.INVENTORY.MOVED')
                              : t('ROTTA_HUB.INVENTORY.READ_OK')
                          }}
                          · {{ slotDoc(slot).name }}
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
                  </div>
                  <dl v-if="fieldsOf(slot).length" class="inv-fields">
                    <template v-for="field in fieldsOf(slot)" :key="field.key">
                      <dt>
                        {{ t(`ROTTA_HUB.INVENTORY.FIELDS.${field.key}`) }}
                      </dt>
                      <dd>{{ field.value }}</dd>
                    </template>
                  </dl>
                  <div
                    v-if="slot === 'rntrc' && anttView"
                    class="inv-antt inv-appear"
                    :class="`is-${anttView.tone}`"
                    role="status"
                    aria-live="polite"
                  >
                    <span class="inv-antt-icon" aria-hidden="true">
                      <span
                        v-if="anttView.tone === 'wait'"
                        class="inv-antt-spin"
                      />
                      <span v-else :class="anttView.icon" class="size-[15px]" />
                    </span>
                    <span class="min-w-0 flex-1">
                      <span class="inv-antt-title">{{ anttView.title }}</span>
                      <span v-if="anttView.holder" class="inv-antt-line">
                        {{ t('ROTTA_HUB.INVENTORY.ANTT.HOLDER') }}:
                        <strong>{{ anttView.holder }}</strong>
                      </span>
                      <span v-if="anttView.detail" class="inv-antt-line">
                        {{ anttView.detail }}
                      </span>
                      <span v-if="anttView.note" class="inv-antt-line">
                        {{ anttView.note }}
                      </span>
                      <span v-if="anttView.source" class="inv-antt-source">
                        {{ anttView.source }}
                      </span>
                      <button
                        v-if="anttView.retry"
                        type="button"
                        class="inv-antt-retry"
                        @click="checkAntt(anttRntrc)"
                      >
                        {{ t('ROTTA_HUB.INVENTORY.ANTT.RETRY') }}
                      </button>
                    </span>
                  </div>
                </div>
              </li>
            </ul>

            <section
              v-if="match"
              class="inv-group inv-match"
              aria-live="polite"
            >
              <div class="flex items-center gap-3">
                <span class="inv-avatar is-large" aria-hidden="true">
                  {{ initials(match.name) }}
                </span>
                <span class="min-w-0 flex-1">
                  <span class="inv-dim block text-[12px]">
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.KNOWN') }}
                  </span>
                  <span class="block truncate text-[15px] font-semibold">
                    {{ match.name }}
                  </span>
                  <span class="inv-dim block text-[12px]">{{ matchLine }}</span>
                  <span
                    v-if="linked?.driver?.id === match.id"
                    class="inv-accent-2 block text-[12px]"
                  >
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.SAME_FREIGHT') }}
                  </span>
                </span>
              </div>
              <p v-if="match.blocked" class="inv-alert-line">
                {{
                  t('ROTTA_HUB.INVENTORY.MATCH.BLOCKED', {
                    reason: match.block_reason,
                  })
                }}
              </p>
              <template v-if="reuse === null">
                <p class="m-0 mt-3 text-[13px]">
                  {{
                    t('ROTTA_HUB.INVENTORY.MATCH.QUESTION', {
                      name: clientName,
                    })
                  }}
                </p>
                <div class="inv-choice">
                  <button
                    type="button"
                    class="inv-btn is-glass"
                    @click="useRegistered(false)"
                  >
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.NO') }}
                  </button>
                  <button
                    type="button"
                    class="inv-btn is-primary"
                    @click="useRegistered(true)"
                  >
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.YES') }}
                  </button>
                </div>
              </template>
              <template v-else-if="reuse && phoneKept === null">
                <p class="m-0 mt-3 text-[13px]">
                  {{
                    t('ROTTA_HUB.INVENTORY.MATCH.PHONE_QUESTION', {
                      phone: formatWhatsapp(match.phone),
                    })
                  }}
                </p>
                <div class="inv-choice">
                  <button
                    type="button"
                    class="inv-btn is-glass"
                    @click="keepPhone(false)"
                  >
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.PHONE_NEW') }}
                  </button>
                  <button
                    type="button"
                    class="inv-btn is-primary"
                    @click="keepPhone(true)"
                  >
                    {{ t('ROTTA_HUB.INVENTORY.MATCH.PHONE_KEEP') }}
                  </button>
                </div>
              </template>
              <p v-else class="m-0 mt-3 flex items-center gap-2 text-[12px]">
                <span
                  class="size-4 shrink-0"
                  :class="
                    reuse
                      ? 'i-lucide-link inv-accent-2'
                      : 'i-lucide-user-plus inv-dim'
                  "
                  aria-hidden="true"
                />
                <span class="inv-dim flex-1">
                  {{
                    reuse
                      ? t('ROTTA_HUB.INVENTORY.MATCH.LINKED')
                      : t('ROTTA_HUB.INVENTORY.MATCH.NEW')
                  }}
                </span>
                <button
                  type="button"
                  class="inv-btn is-plain is-small"
                  @click="reuse = null"
                >
                  {{ t('ROTTA_HUB.INVENTORY.MATCH.CHANGE') }}
                </button>
              </p>
            </section>

            <div data-section="phone" class="inv-phone">
              <h3 class="inv-section-label">
                {{ t('ROTTA_HUB.INVENTORY.PHONE.LABEL') }}
              </h3>
              <label
                class="inv-field"
                :class="{
                  'is-error': phoneError,
                  'is-flash': flash === 'phone',
                }"
              >
                <span
                  class="i-lucide-message-circle inv-field-icon"
                  aria-hidden="true"
                />
                <span class="inv-dim text-[14px]">{{
                  t('ROTTA_HUB.INVENTORY.PHONE.COUNTRY')
                }}</span>
                <input
                  ref="phoneInput"
                  :value="phone"
                  type="tel"
                  inputmode="tel"
                  autocomplete="off"
                  class="inv-input"
                  :placeholder="t('ROTTA_HUB.INVENTORY.PHONE.PLACEHOLDER')"
                  :aria-invalid="phoneError"
                  aria-describedby="inv-phone-help"
                  @input="onPhoneInput"
                  @blur="phoneTouched = true"
                />
                <span
                  v-if="issue === 'CHECKING'"
                  class="i-lucide-loader-circle inv-dim size-4 shrink-0 motion-safe:animate-spin"
                  aria-hidden="true"
                />
                <span
                  v-else-if="!issue"
                  class="i-lucide-circle-check inv-ok-icon"
                  aria-hidden="true"
                />
              </label>
              <p
                id="inv-phone-help"
                class="inv-help"
                :class="{ 'is-error': phoneError }"
              >
                {{ phoneMessage }}
              </p>
            </div>

            <div class="inv-whatsapp-group mt-5">
              <DriverGroupCard
                :contact="contact"
                :freight-id="freight?.id || ''"
                :driver-phone="groupDriverPhone"
                :driver-name="groupDriverName"
                :start-open="false"
              />
            </div>
          </div>

          <footer class="inv-footer">
            <p
              role="status"
              class="inv-status"
              :class="{ 'is-error': sendError }"
            >
              {{ sendError || blocker }}
            </p>
            <button
              type="button"
              class="inv-btn is-primary is-large"
              :disabled="!canSend"
              :aria-busy="sending"
              :title="t('ROTTA_HUB.INVENTORY.SHORTCUT')"
              @click="send"
            >
              <span
                v-if="sending"
                class="i-lucide-loader-circle size-4 motion-safe:animate-spin"
                aria-hidden="true"
              />
              {{
                sending
                  ? t('ROTTA_HUB.INVENTORY.SENDING')
                  : t('ROTTA_HUB.INVENTORY.CONFIRM')
              }}
            </button>
          </footer>
        </section>

        <div
          v-if="dragDepth && !dragSlot"
          class="inv-dropzone"
          aria-hidden="true"
        >
          <span class="inv-dropzone-pill">
            <span class="i-lucide-arrow-down-to-line size-5" />
            {{ t('ROTTA_HUB.INVENTORY.DROP_HERE') }}
          </span>
        </div>

        <div v-if="confirmClose" class="inv-scrim">
          <div
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="inv-discard-title"
            aria-describedby="inv-discard-text"
            class="inv-alert"
          >
            <span class="inv-alert-icon" aria-hidden="true">
              <span class="i-lucide-file-warning size-7" />
            </span>
            <h3 id="inv-discard-title" class="m-0 text-[15px] font-semibold">
              {{ t('ROTTA_HUB.INVENTORY.DISCARD.TITLE') }}
            </h3>
            <p
              id="inv-discard-text"
              class="inv-dim m-0 mt-1 text-[12px] leading-4"
            >
              {{ t('ROTTA_HUB.INVENTORY.DISCARD.TEXT') }}
            </p>
            <div class="inv-alert-actions">
              <button type="button" class="inv-btn is-danger" @click="shut">
                {{ t('ROTTA_HUB.INVENTORY.DISCARD.CONFIRM') }}
              </button>
              <button
                type="button"
                class="inv-btn is-primary"
                autofocus
                @click="confirmClose = false"
              >
                {{ t('ROTTA_HUB.INVENTORY.DISCARD.KEEP') }}
              </button>
            </div>
          </div>
        </div>
      </div>
    </dialog>

    <button
      v-if="minimized"
      type="button"
      class="inv-dock"
      :aria-label="t('ROTTA_HUB.INVENTORY.RESTORE', { name: clientName })"
      @click="restore"
    >
      <span class="inv-dock-icon" aria-hidden="true">
        <span
          :class="
            reading
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : 'i-lucide-clipboard-list'
          "
          class="size-4"
        />
      </span>
      <span class="truncate">
        {{ t('ROTTA_HUB.INVENTORY.TITLE') }}
        <span class="inv-dim">· {{ clientName }}</span>
      </span>
    </button>
  </Teleport>
</template>

<style scoped>
/* Palette: muted, warm glass (light) and smoked glass (dark). */
.inv-panel,
.inv-dock {
  /* Same muted palette as the rest of the app (_rotta-macos.scss) */
  --g-window: var(--rotta-glass, rgb(250 247 242 / 0.84));
  --g-side: rgb(255 255 255 / 0.5);
  --g-card: rgb(255 255 255 / 0.72);
  --g-hover: rgb(13 13 13 / 0.05);
  --g-press: rgb(13 13 13 / 0.08);
  --g-line: rgb(13 13 13 / 0.08);
  --g-edge: rgb(255 255 255 / 0.75);
  --ink: var(--rotta-ink, #1f1b16);
  --ink-2: var(--rotta-ink-2, #5f574d);
  --ink-3: var(--rotta-ink-3, #8c8174);
  --accent: var(--rotta-accent, #b0623a);
  --accent-ink: #fff;
  --accent-soft: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.12);
  --accent-2: var(--rotta-accent-ink, #b0623a);
  --sage: #408078;
  --sage-soft: rgb(64 128 120 / 0.14);
  --amber: #9a6a1f;
  --amber-soft: rgb(176 124 40 / 0.13);
  --brick: #a25353;
  --brick-soft: rgb(162 83 83 / 0.1);
  --focus: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.45);
  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Inter',
    system-ui, sans-serif;
  color: var(--ink);
}
:global(.dark .inv-panel),
:global(.dark .inv-dock) {
  --g-window: var(--rotta-glass, rgb(32 31 28 / 0.84));
  --g-side: rgb(255 255 255 / 0.05);
  --g-card: rgb(255 255 255 / 0.06);
  --g-hover: rgb(255 255 255 / 0.06);
  --g-press: rgb(255 255 255 / 0.1);
  --g-line: rgb(255 255 255 / 0.08);
  --g-edge: rgb(255 255 255 / 0.12);
  --ink: var(--rotta-ink, #ede9e2);
  --ink-2: var(--rotta-ink-2, #b4aea3);
  --ink-3: var(--rotta-ink-3, #8c8579);
  --accent: var(--rotta-accent, #c97a50);
  --accent-soft: rgb(var(--rotta-accent-rgb, 230 170 135) / 0.16);
  --accent-2: var(--rotta-accent-ink, #e6aa87);
  --sage: #80b6ae;
  --sage-soft: rgb(128 182 174 / 0.16);
  --amber: #e0b46a;
  --amber-soft: rgb(224 180 106 / 0.14);
  --brick: #d69292;
  --brick-soft: rgb(214 146 146 / 0.13);
  --focus: rgb(var(--rotta-accent-rgb, 230 170 135) / 0.5);
}

/* Window */
.inv-sheet[open] {
  display: grid;
  place-items: center;
}
.inv-sheet::backdrop {
  background: rgb(31 28 25 / 0.2);
  backdrop-filter: blur(14px) saturate(120%);
}
.inv-panel {
  position: relative;
  display: grid;
  grid-template-columns: 256px minmax(0, 1fr);
  width: min(1060px, calc(100vw - 48px));
  height: min(720px, calc(100dvh - 48px));
  overflow: hidden;
  border-radius: 26px;
  background: var(--g-window);
  backdrop-filter: blur(48px) saturate(170%);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px rgb(0 0 0 / 0.14),
    0 34px 90px -24px rgb(0 0 0 / 0.38),
    0 10px 30px -12px rgb(0 0 0 / 0.18);
  user-select: none;
  cursor: default;
  animation: inv-open 220ms cubic-bezier(0.2, 0.9, 0.3, 1);
  transition:
    width 300ms cubic-bezier(0.32, 0.72, 0, 1),
    height 300ms cubic-bezier(0.32, 0.72, 0, 1);
}
.inv-panel.is-zoomed {
  width: calc(100vw - 16px);
  height: calc(100dvh - 16px);
}

/* Sidebar: a floating glass panel inside the window */
.inv-side {
  display: flex;
  flex-direction: column;
  gap: 2px;
  margin: 10px 0 10px 10px;
  padding: 14px 10px 12px;
  border-radius: 18px;
  background: var(--g-side);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line),
    0 6px 20px -10px rgb(0 0 0 / 0.18);
  backdrop-filter: blur(24px) saturate(160%);
  min-height: 0;
  overflow-y: auto;
  scrollbar-width: none;
}
.inv-lights {
  display: flex;
  gap: 9px;
  padding: 0 4px 14px;
}
.inv-light {
  display: grid;
  place-items: center;
  width: 15px;
  height: 15px;
  padding: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px rgb(0 0 0 / 0.2);
  /* Glyphs always visible: the team must see which one closes */
  color: rgb(0 0 0 / 0.5);
}
.inv-light > span {
  width: 10px;
  height: 10px;
}
.inv-light.is-close {
  background: #ec6a5e;
}
.inv-light.is-min {
  background: #f4bf4f;
}
.inv-light.is-zoom {
  background: #61c554;
}
.inv-lights:hover .inv-light,
.inv-light:focus-visible {
  color: rgb(0 0 0 / 0.7);
}
.inv-light:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3px var(--focus);
}
.inv-light:active {
  filter: brightness(0.82);
}
.inv-light:disabled {
  background: rgb(0 0 0 / 0.12);
}
.inv-mobile-close {
  display: none;
}
.inv-client {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 6px 6px 14px;
}
.inv-avatar {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 34px;
  height: 34px;
  border-radius: 999px;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #c9a58d),
    var(--rotta-accent-bottom, #a67a62)
  );
  color: #fff;
  font-size: 13px;
  font-weight: 600;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.35);
}
.inv-avatar.is-large {
  width: 40px;
  height: 40px;
  background: linear-gradient(180deg, #8fa3b5, #64798c);
}
.inv-client-name {
  display: block;
  overflow: hidden;
  font-size: 13px;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.inv-client-sub {
  display: block;
  color: var(--ink-3);
  font-size: 11px;
}
.inv-side-label,
.inv-section-label {
  margin: 0;
  padding: 0 8px 4px;
  color: var(--ink-3);
  font-size: 11px;
  font-weight: 600;
}
.inv-steps {
  display: grid;
  gap: 1px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.inv-step {
  display: flex;
  align-items: center;
  gap: 9px;
  width: 100%;
  height: 30px;
  padding: 0 8px;
  border-radius: 9px;
  font-size: 13px;
  text-align: start;
  color: var(--ink);
}
.inv-step:hover {
  background: var(--g-hover);
}
.inv-step:active {
  background: var(--g-press);
}
.inv-step.is-active {
  background: var(--g-press);
  font-weight: 500;
}
.inv-step-icon {
  width: 16px;
  height: 16px;
  color: var(--accent);
}
.inv-step-state {
  display: grid;
  place-items: center;
  width: 16px;
  height: 16px;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1.25px var(--ink-3);
  opacity: 0.7;
}
.inv-step-state.is-done {
  background: var(--sage);
  box-shadow: none;
  color: #fff;
  opacity: 1;
}
.inv-step-state > span {
  width: 11px;
  height: 11px;
}
.inv-side-note {
  display: flex;
  gap: 8px;
  margin: auto 0 0;
  padding: 14px 8px 2px;
  color: var(--ink-3);
  font-size: 11px;
  line-height: 15px;
}
.inv-note-icon {
  flex-shrink: 0;
  width: 14px;
  height: 14px;
}

/* Main column */
.inv-main {
  display: flex;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
}
.inv-toolbar {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 18px 22px 12px 24px;
}
.inv-title {
  margin: 0;
  font-size: 17px;
  font-weight: 650;
  letter-spacing: -0.01em;
}
.inv-subtitle {
  margin: 1px 0 0;
  overflow: hidden;
  color: var(--ink-2);
  font-size: 12px;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.inv-body {
  flex: 1;
  min-height: 0;
  padding: 4px 24px 24px;
  overflow-y: auto;
  overscroll-behavior: contain;
  user-select: text;
  scrollbar-width: thin;
  scrollbar-color: transparent transparent;
}
.inv-body.is-scrolling {
  scrollbar-color: rgb(0 0 0 / 0.32) transparent;
}
:global(.dark .inv-body.is-scrolling) {
  scrollbar-color: rgb(255 255 255 / 0.3) transparent;
}
.inv-body::-webkit-scrollbar {
  width: 11px;
}
.inv-body::-webkit-scrollbar-thumb {
  border: 3px solid transparent;
  border-radius: 999px;
  background: transparent;
  background-clip: padding-box;
}
.inv-body.is-scrolling::-webkit-scrollbar-thumb {
  background-color: rgb(0 0 0 / 0.32);
}
.inv-lede {
  max-width: 62ch;
  margin: 0 0 18px;
  color: var(--ink-2);
  font-size: 13px;
  line-height: 19px;
}
.inv-notice {
  margin: 0 0 12px;
  color: var(--brick);
  font-size: 12px;
}
.inv-section-label {
  padding: 0 2px 8px;
}
.inv-phone {
  scroll-margin-bottom: 16px;
}

/* Rows of files still being read */
.inv-loose {
  display: grid;
  gap: 8px;
  margin: 0 0 18px;
  padding: 0;
  list-style: none;
}
.inv-row {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 10px 12px;
  border-radius: 14px;
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line);
}
.inv-row-icon {
  flex-shrink: 0;
  width: 18px;
  height: 18px;
}
.inv-row-icon.is-busy {
  color: var(--accent-2);
}
.inv-row-icon.is-error {
  color: var(--brick);
}
.inv-row-title {
  display: block;
  overflow: hidden;
  font-size: 13px;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.inv-row-sub {
  display: block;
  color: var(--ink-2);
  font-size: 11px;
}
.inv-row-sub.is-error {
  color: var(--brick);
}

/* Document cards */
.inv-cards {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(232px, 1fr));
  gap: 14px;
  margin: 0 0 24px;
  padding: 0;
  list-style: none;
}
.inv-card {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  border-radius: 18px;
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line),
    0 8px 24px -16px rgb(0 0 0 / 0.25);
  scroll-margin-top: 12px;
  transition: box-shadow 160ms ease;
}
.inv-card.is-target,
.inv-card.is-flash,
.inv-field.is-flash {
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 3px var(--focus);
}
.inv-preview {
  position: relative;
  display: grid;
  place-items: center;
  aspect-ratio: 16 / 10;
  margin: 8px 8px 0;
  overflow: hidden;
  border-radius: 12px;
  background: var(--g-hover);
}
.inv-preview.is-empty {
  gap: 10px;
  align-content: center;
  width: calc(100% - 16px);
  border: 1.5px dashed var(--g-line);
  background: transparent;
  transition: background-color 150ms ease;
}
.inv-preview.is-empty:hover:not(:disabled) {
  background: var(--g-hover);
}
.inv-preview.is-empty:active:not(:disabled) {
  background: var(--g-press);
}
.inv-preview-hint {
  padding: 0 12px;
  color: var(--ink-3);
  font-size: 12px;
  text-align: center;
}
.inv-thumb {
  width: 100%;
  height: 100%;
  object-fit: cover;
}
.inv-tile {
  display: grid;
  place-items: center;
  width: 46px;
  height: 46px;
  border-radius: 13px;
  color: #fff;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.3);
}
.inv-tile-cnh {
  background: linear-gradient(180deg, #7f93a7, #5f7589);
}
.inv-tile-crlv {
  background: linear-gradient(180deg, #c9a36d, #a9824c);
}
.inv-tile-rntrc {
  background: linear-gradient(180deg, #86a687, #658767);
}
.inv-badge {
  position: absolute;
  top: 8px;
  right: 8px;
  width: 22px;
  height: 22px;
  display: grid;
  place-items: center;
  border-radius: 999px;
  background-color: var(--sage);
  color: #fff;
  box-shadow: 0 2px 8px -2px rgb(0 0 0 / 0.35);
}
.inv-card-body {
  padding: 12px 14px 14px;
}
.inv-card-title {
  display: block;
  font-size: 13px;
  font-weight: 600;
}
.inv-card-sub {
  display: block;
  margin-top: 1px;
  overflow: hidden;
  color: var(--ink-2);
  font-size: 11px;
  line-height: 15px;
}
.inv-card-sub.is-ok {
  color: var(--sage);
  white-space: nowrap;
  text-overflow: ellipsis;
}
.inv-fields {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr);
  gap: 5px 12px;
  margin: 12px 0 0;
  padding-top: 10px;
  border-top: 0.5px solid var(--g-line);
  font-size: 12px;
}
.inv-fields dt {
  color: var(--ink-2);
}
.inv-fields dd {
  margin: 0;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  overflow-wrap: anywhere;
}
/* ANTT status: a small grouped row under the RNTRC, tinted by the result */
.inv-antt {
  --tone: var(--ink-3);
  --tone-soft: var(--g-hover);
  display: flex;
  align-items: flex-start;
  gap: 10px;
  margin-top: 12px;
  padding: 10px 12px;
  border-radius: 12px;
  background: var(--tone-soft);
  box-shadow: inset 0 0 0 0.5px var(--g-line);
  font-size: 12px;
  line-height: 1.4;
  transition: background-color 200ms ease;
}
.inv-antt.is-ok {
  --tone: var(--sage);
  --tone-soft: var(--sage-soft);
}
.inv-antt.is-warn {
  --tone: var(--amber);
  --tone-soft: var(--amber-soft);
}
.inv-antt-icon {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 26px;
  height: 26px;
  margin-top: 1px;
  border-radius: 999px;
  color: #fff;
  background: var(--tone);
  box-shadow: inset 0 0.5px 0 rgb(255 255 255 / 0.3);
}
.inv-antt.is-wait .inv-antt-icon,
.inv-antt.is-muted .inv-antt-icon {
  color: var(--ink-2);
  background: var(--g-card);
  box-shadow: inset 0 0 0 0.5px var(--g-line);
}
.inv-antt-spin {
  width: 13px;
  height: 13px;
  border: 1.5px solid var(--g-line);
  border-top-color: var(--ink-2);
  border-radius: 999px;
  animation: inv-spin 800ms linear infinite;
}
.inv-antt-title {
  display: block;
  font-size: 13px;
  font-weight: 600;
  letter-spacing: -0.005em;
  color: var(--ink);
}
.inv-antt.is-ok .inv-antt-title,
.inv-antt.is-warn .inv-antt-title {
  color: var(--tone);
}
.inv-antt-line {
  display: block;
  color: var(--ink-2);
  overflow-wrap: anywhere;
}
.inv-antt-line strong {
  font-weight: 500;
  color: var(--ink);
}
.inv-antt-source {
  display: block;
  margin-top: 3px;
  font-size: 11px;
  color: var(--ink-3);
}
.inv-antt-retry {
  display: inline-block;
  margin-top: 8px;
  padding: 4px 10px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 500;
  color: var(--ink);
  background: var(--g-card);
  box-shadow: inset 0 0 0 0.5px var(--g-line);
  transition: background-color 150ms ease;
}
.inv-antt-retry:hover {
  background: var(--g-press);
}
.inv-antt-retry:active {
  transform: scale(0.97);
}
@keyframes inv-spin {
  to {
    transform: rotate(360deg);
  }
}
@media (prefers-reduced-motion: reduce) {
  .inv-antt-spin {
    animation-duration: 2.4s;
  }
}
/* Remove sits on the picture, like the delete control on a Finder preview */
.inv-remove {
  position: absolute;
  top: 8px;
  left: 8px;
  display: grid;
  place-items: center;
  width: 26px;
  height: 26px;
  border-radius: 999px;
  background: rgb(30 28 25 / 0.45);
  color: #fff;
  backdrop-filter: blur(12px);
  opacity: 0;
  transition:
    opacity 140ms ease,
    background-color 120ms ease;
}
.inv-card:hover .inv-remove,
.inv-remove:focus-visible {
  opacity: 1;
}
.inv-remove:hover {
  background: var(--brick);
}
.inv-remove:active {
  filter: brightness(0.88);
}
.inv-remove:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3px var(--focus);
}
@media (hover: none) {
  .inv-remove {
    opacity: 1;
  }
}

/* Driver already on the freight */
.inv-unlink-ask {
  margin-top: 12px;
  padding: 12px;
  border-radius: 12px;
  background: var(--brick-soft);
}

/* Known driver */
.inv-group {
  margin: 0 0 24px;
  padding: 16px;
  border-radius: 18px;
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line);
}
.inv-alert-line {
  margin: 12px 0 0;
  padding: 8px 12px;
  border-radius: 10px;
  background: var(--brick-soft);
  color: var(--brick);
  font-size: 12px;
}
.inv-choice {
  display: flex;
  justify-content: flex-end;
  gap: 8px;
  margin-top: 12px;
}

/* WhatsApp field */
.inv-field {
  display: flex;
  align-items: center;
  gap: 8px;
  max-width: 420px;
  height: 40px;
  padding: 0 12px;
  border-radius: 12px;
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line);
  transition: box-shadow 150ms ease;
  cursor: text;
}
.inv-field:focus-within {
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 3.5px var(--focus);
}
.inv-field.is-error {
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 3px var(--brick-soft),
    0 0 0 1px var(--brick);
}
.inv-field-icon,
.inv-ok-icon {
  flex-shrink: 0;
  width: 17px;
  height: 17px;
  color: var(--sage);
}
.inv-input {
  flex: 1;
  min-width: 0;
  margin: 0 !important;
  height: auto !important;
  padding: 0 !important;
  border: 0 !important;
  background: transparent !important;
  box-shadow: none !important;
  outline: none !important;
  color: var(--ink);
  font: inherit;
  font-size: 15px;
  font-variant-numeric: tabular-nums;
}
.inv-input::placeholder {
  color: var(--ink-3);
}
.inv-help {
  margin: 6px 2px 0;
  color: var(--ink-2);
  font-size: 11px;
}
.inv-help.is-error {
  color: var(--brick);
}

/* Footer bar */
.inv-footer {
  display: flex;
  align-items: center;
  gap: 16px;
  padding: 12px 18px 14px 24px;
  border-top: 0.5px solid var(--g-line);
  background: linear-gradient(to top, var(--g-side), transparent);
}
.inv-status {
  flex: 1;
  min-width: 0;
  margin: 0;
  color: var(--ink-2);
  font-size: 12px;
}
.inv-status.is-error {
  color: var(--brick);
}

/* Buttons: capsules that darken when pressed, as on macOS */
.inv-btn {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  gap: 6px;
  height: 28px;
  padding: 0 14px;
  border-radius: 999px;
  font-size: 13px;
  font-weight: 500;
  white-space: nowrap;
  color: var(--ink);
  transition:
    background-color 120ms ease,
    filter 120ms ease,
    box-shadow 120ms ease;
}
.inv-btn:focus-visible,
.inv-step:focus-visible,
.inv-preview:focus-visible,
.inv-icon-btn:focus-visible,
.inv-dock:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3.5px var(--focus);
}
.inv-btn:disabled {
  opacity: 0.45;
}
.inv-btn.is-glass {
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line),
    0 2px 6px -3px rgb(0 0 0 / 0.2);
}
.inv-btn.is-glass:hover:not(:disabled) {
  background: var(--g-side);
}
.inv-btn.is-glass:active:not(:disabled),
.inv-btn.is-plain:active:not(:disabled) {
  background: var(--g-press);
}
.inv-btn.is-plain {
  color: var(--accent);
}
.inv-btn.is-plain:hover:not(:disabled) {
  background: var(--accent-soft);
}
.inv-btn.is-small {
  height: 24px;
  padding: 0 10px;
  font-size: 12px;
}
.inv-btn.is-primary {
  background: var(--accent);
  color: var(--accent-ink);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.22),
    0 4px 12px -6px var(--accent);
}
.inv-btn.is-primary:active:not(:disabled) {
  filter: brightness(0.9);
}
.inv-btn.is-primary:disabled {
  box-shadow: none;
}
.inv-btn.is-danger {
  background: var(--brick-soft);
  color: var(--brick);
}
.inv-btn.is-danger:active {
  filter: brightness(0.92);
}
.inv-btn.is-large {
  height: 34px;
  padding: 0 18px;
  font-size: 13px;
  font-weight: 600;
}
.inv-count {
  color: var(--ink-3);
  font-variant-numeric: tabular-nums;
}
.inv-icon-btn {
  display: grid;
  place-items: center;
  width: 24px;
  height: 24px;
  border-radius: 999px;
  color: var(--ink-3);
}
.inv-icon-btn:hover {
  background: var(--g-hover);
}
.inv-icon-btn:active {
  background: var(--g-press);
}
.inv-dim {
  color: var(--ink-2);
}
.inv-accent-2 {
  color: var(--accent-2);
}

/* Drop overlay over the whole window */
.inv-dropzone {
  position: absolute;
  inset: 0;
  display: grid;
  place-items: center;
  border-radius: inherit;
  background: var(--accent-soft);
  box-shadow: inset 0 0 0 2px var(--accent);
  pointer-events: none;
}
.inv-dropzone-pill {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 10px 18px;
  border-radius: 999px;
  background: var(--accent);
  color: #fff;
  font-size: 13px;
  font-weight: 600;
  box-shadow: 0 10px 30px -10px rgb(0 0 0 / 0.4);
}

/* Discard alert: centered macOS 26 alert */
.inv-scrim {
  position: absolute;
  inset: 0;
  z-index: 10;
  display: grid;
  place-items: center;
  padding: 24px;
  background: rgb(0 0 0 / 0.12);
}
.inv-alert {
  display: flex;
  flex-direction: column;
  align-items: center;
  width: 100%;
  max-width: 280px;
  padding: 20px 16px 16px;
  border-radius: 24px;
  background: var(--g-window);
  backdrop-filter: blur(40px) saturate(170%);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px rgb(0 0 0 / 0.14),
    0 24px 60px -20px rgb(0 0 0 / 0.45);
  text-align: center;
  animation: inv-open 180ms cubic-bezier(0.2, 0.9, 0.3, 1);
}
.inv-alert-icon {
  display: grid;
  place-items: center;
  width: 52px;
  height: 52px;
  margin-bottom: 10px;
  border-radius: 14px;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #c9a58d),
    var(--rotta-accent-bottom, #a67a62)
  );
  color: #fff;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.35);
}
.inv-alert-actions {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 8px;
  width: 100%;
  margin-top: 16px;
}

/* Minimised window: a pill near the bottom, like the Dock */
.inv-dock {
  position: fixed;
  bottom: 18px;
  left: 50%;
  z-index: 60;
  display: flex;
  align-items: center;
  gap: 10px;
  max-width: min(360px, calc(100vw - 32px));
  height: 44px;
  padding: 0 16px 0 6px;
  border-radius: 999px;
  background: var(--g-window);
  backdrop-filter: blur(30px) saturate(170%);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px rgb(0 0 0 / 0.14),
    0 14px 34px -12px rgb(0 0 0 / 0.4);
  font-size: 13px;
  font-weight: 500;
  translate: -50% 0;
  cursor: default;
  animation: inv-genie 300ms cubic-bezier(0.32, 0.72, 0, 1);
}
.inv-dock:active {
  filter: brightness(0.94);
}
.inv-dock-icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 32px;
  height: 32px;
  border-radius: 999px;
  background: var(--accent);
  color: #fff;
}

.inv-shake {
  animation: inv-nudge 360ms cubic-bezier(0.36, 0.07, 0.19, 0.97);
}
.inv-appear {
  animation: inv-appear 260ms cubic-bezier(0.2, 0.9, 0.3, 1);
}
@keyframes inv-open {
  from {
    opacity: 0;
    transform: scale(0.97);
  }
}
@keyframes inv-appear {
  from {
    opacity: 0;
    transform: scale(0.92);
  }
}
@keyframes inv-genie {
  from {
    opacity: 0;
    transform: translateY(24px) scale(0.9);
  }
}
@keyframes inv-nudge {
  20%,
  60% {
    transform: translateX(-6px);
  }
  40%,
  80% {
    transform: translateX(6px);
  }
}

/* Phone and small windows: one column, a sheet from the bottom */
@media (max-width: 767px) {
  .inv-sheet[open] {
    place-items: end stretch;
  }
  .inv-panel,
  .inv-panel.is-zoomed {
    grid-template-columns: minmax(0, 1fr);
    grid-template-rows: auto minmax(0, 1fr);
    width: 100%;
    height: 94dvh;
    border-radius: 24px 24px 0 0;
    translate: none !important;
    animation: inv-rise 380ms cubic-bezier(0.32, 0.72, 0, 1);
  }
  .inv-side {
    flex-direction: row;
    flex-wrap: wrap;
    align-items: center;
    margin: 0;
    padding: 12px 14px 8px;
    border-radius: 0;
    background: transparent;
    box-shadow: none;
    backdrop-filter: none;
    overflow: visible;
  }
  .inv-lights,
  .inv-side-label,
  .inv-side-note {
    display: none;
  }
  .inv-mobile-close {
    display: grid;
    order: 2;
    place-items: center;
    width: 30px;
    height: 30px;
    margin-left: auto;
    border-radius: 999px;
    background: var(--g-hover);
    color: var(--ink-2);
  }
  .inv-client {
    flex: 1;
    padding: 0;
  }
  .inv-steps {
    order: 3;
    display: flex;
    gap: 6px;
    width: 100%;
    margin-top: 10px;
    overflow-x: auto;
    scrollbar-width: none;
  }
  .inv-step {
    height: 30px;
    padding: 0 10px;
    border-radius: 999px;
    background: var(--g-card);
    white-space: nowrap;
  }
  .inv-toolbar {
    padding: 6px 14px 10px;
  }
  .inv-toolbar .min-w-0 {
    display: none;
  }
  .inv-toolbar .inv-btn {
    width: 100%;
  }
  .inv-body {
    padding: 4px 14px 20px;
  }
  .inv-cards {
    grid-template-columns: minmax(0, 1fr);
  }
  .inv-field {
    max-width: none;
  }
  .inv-footer {
    flex-direction: column;
    align-items: stretch;
    gap: 8px;
    padding: 10px 14px max(14px, env(safe-area-inset-bottom));
  }
  .inv-status {
    text-align: center;
  }
  .inv-btn.is-large {
    height: 44px;
    font-size: 15px;
  }
}
@keyframes inv-rise {
  from {
    transform: translateY(100%);
  }
}

@media (prefers-reduced-motion: reduce) {
  .inv-panel,
  .inv-alert,
  .inv-dock {
    animation: inv-fade 160ms ease;
    transition: none;
  }
  .inv-shake,
  .inv-appear {
    animation: none;
  }
}
@media (prefers-reduced-transparency: reduce) {
  .inv-panel,
  .inv-dock,
  .inv-alert {
    --g-window: rgb(246 244 239);
    backdrop-filter: none;
  }
  :global(.dark .inv-panel),
  :global(.dark .inv-dock),
  :global(.dark .inv-alert) {
    --g-window: rgb(39 37 34);
  }
}
@keyframes inv-fade {
  from {
    opacity: 0;
  }
}
</style>

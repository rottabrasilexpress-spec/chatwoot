import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { docMaker } from 'dashboard/helper/docMaker';
import {
  hubDoc,
  newMoveOf,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';
import { hubReason, waitHubJob } from 'dashboard/helper/hubJob';
import { prepareClientDocument } from '../RottaHub/inventoryDocs';
import {
  changedKeys,
  formValues,
  holdsBack,
  stepIndex,
  valuesToSave,
} from './docFields';
import { draftPapers } from './docPapers';

export const STEPS = ['check', 'pdf', 'send', 'track'];
const CHECK_POLL_MS = 2000;
const CHECK_LIMIT_MS = 300000;
const PROGRESS_POLL_MS = 900;
const MAX_READS = 6;
// The server delivers in up to three tries; after this the trail tells.
const PROGRESS_LIMIT_MS = 180000;

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

// AI reading of the conversation → field of the form.
const CHECKED = {
  origin_address: 'originAddress',
  destination_address: 'destinationAddress',
  collection_date: 'collectionDate',
  delivery_date: 'deliveryDate',
  freight_value: 'freightValue',
  items: 'inventoryRaw',
};

// Everything the window does: read, save, draw, send and follow. Each opening
// gets its own run; an answer of a previous one is dropped.
export function useDocMaker({ onContact, onLabels, contact } = {}) {
  const step = ref('check');
  const loading = ref(true);
  const loadError = ref('');
  const form = reactive({});
  const stored = ref({});
  const record = ref({});
  const known = ref(null);
  const touched = reactive(new Set());
  const learned = new Set();
  const review = ref(null);
  const excluded = ref([]);
  const checks = ref({});
  const checking = ref(false);
  const checkFailed = ref(false);
  const seconds = ref(0);
  const reading = ref('');
  const readNotes = ref([]);
  const fileNames = ref([]);
  const draftFiles = ref([]);
  const several = ref(0);
  const working = ref('');
  const error = ref('');
  const preview = ref(null);
  const pdf = ref(null);
  const identity = ref({ state: '' });
  const accepted = reactive(new Set());
  const options = reactive({ days: 3, emails: [], order: 'simultaneous' });
  // The team's copy e-mails: saved in the hub, and others already used.
  const emails = reactive({ saved: [], known: [], saving: false });
  const readDraft = ref(null);
  // When each step of the send was reached, for the live route.
  const reached = ref([]);
  const progress = ref(null);
  const slow = ref(false);
  // The freight whose contract is already signed, when another one is asked for.
  const signedMove = ref('');
  let draftId = '';
  let skipCheck = null;
  let clock = null;
  let run = 0;

  const alive = mine => mine === run && docMaker.open;
  const call = (op, payload = {}) =>
    RottaHubAPI.documents(docMaker.contactId, {
      op,
      conversation_id: docMaker.conversationId || undefined,
      freight_id: docMaker.freightId || undefined,
      document_type: docMaker.type,
      excluded_files: excluded.value,
      ...payload,
    });
  const job = async (op, payload) => {
    const { data } = await call(op, payload);
    return waitHubJob(data.job_id);
  };

  const changed = computed(() =>
    changedKeys(docMaker.type, form, stored.value)
  );
  const isNew = computed(() => Boolean(draftId) && !docMaker.freightId);
  const holding = computed(() => holdsBack(docMaker.type, form));
  const notices = computed(() => review.value?.warnings || []);
  const live = computed(() =>
    Boolean(review.value?.blockers?.some(item => item.id === 'live'))
  );

  // Values that arrive never write over what the agent already typed, nor
  // over the name and the CPF read from the client's document.
  const fill = values => {
    Object.entries(formValues(docMaker.type, values)).forEach(
      ([key, value]) => {
        if (!touched.has(key) && !learned.has(key)) form[key] = value;
      }
    );
  };
  const edit = (key, value) => {
    touched.add(key);
    form[key] = value;
    docMaker.busy = true;
  };
  const undo = key => {
    touched.delete(key);
    learned.delete(key);
    form[key] = stored.value[key];
  };
  // A paper read here keeps its reading when the review comes again.
  const keepReadings = files =>
    (files || []).map(file => {
      const before = review.value?.files?.find(item => item.id === file.id);
      return file.reading?.status === 'new' && before?.reading
        ? { ...file, reading: before.reading }
        : file;
    });
  const useEmails = data => {
    const first = !emails.saved.length && !options.emails.length;
    emails.saved = data.copy_emails || [];
    emails.known = data.known_emails || [];
    if (first) options.emails = [...emails.saved];
  };
  const useReview = data => {
    useEmails(data);
    review.value = { ...data, files: keepReadings(data.files) };
    record.value = data.form;
    stored.value = formValues(docMaker.type, data.form);
    fill(data.form);
    options.days = options.days || data.deadline_days;
  };

  // Each paper is read once; the hub keeps the reading for the next time.
  const setReading = (id, found) => {
    if (!review.value) return;
    review.value = {
      ...review.value,
      files: review.value.files.map(file =>
        file.id === id ? { ...file, reading: found } : file
      ),
    };
  };
  const readPaper = async (id, mine = run) => {
    const file = review.value?.files.find(item => item.id === id);
    if (!file || file.reading?.status === 'reading') return;
    const empty = { kind: file.reading?.kind || '', fields: [], notes: [] };
    setReading(id, { ...empty, status: 'reading' });
    try {
      const data = await job('read_file', { file_id: id });
      if (alive(mine)) setReading(id, data.reading);
    } catch (failed) {
      if (!alive(mine)) return;
      setReading(id, {
        ...empty,
        status: 'failed',
        notes: ['Não deu para ler agora. Confira os dados pela imagem.'],
      });
    }
  };
  const readPapers = async mine => {
    const waiting = (review.value?.files || [])
      .filter(file => file.reading?.status === 'new')
      .slice(0, MAX_READS);
    const next = async () => {
      const file = waiting.shift();
      if (!file || !alive(mine)) return;
      await readPaper(file.id, mine);
      await next();
    };
    await Promise.all([next(), next()]);
  };

  const loadReview = async mine => {
    const { data } = await call('review');
    if (!alive(mine)) return;
    useReview(data.review);
    options.days = data.review.deadline_days || 3;
    readPapers(mine);
  };

  // The AI reads the whole conversation; often it already did when the
  // client's document arrived, and the answer comes at once.
  const readConversation = async mine => {
    checking.value = true;
    const started = Date.now();
    clock = setInterval(() => {
      seconds.value = Math.round((Date.now() - started) / 1000);
    }, 1000);
    const skipped = new Promise(resolve => {
      skipCheck = resolve;
    });
    const read = async () => {
      const { data } = await RottaHubAPI.contractPreview(
        docMaker.conversationId,
        docMaker.messageId
      );
      /* eslint-disable no-await-in-loop */
      while (alive(mine) && Date.now() - started < CHECK_LIMIT_MS) {
        const { data: answer } = await RottaHubAPI.contractCheck(data.job_id);
        if (answer.status === 'done') return answer.result?.fields || [];
        if (answer.status === 'failed') break;
        await wait(CHECK_POLL_MS);
      }
      /* eslint-enable no-await-in-loop */
      return null;
    };
    const rows = await Promise.race([read().catch(() => null), skipped]);
    clearInterval(clock);
    if (!alive(mine)) return;
    checkFailed.value = !rows;
    checks.value = Object.fromEntries(
      (rows || []).map(row => [CHECKED[row.key] || row.key, row])
    );
    const values = await job('contract', { draft_id: draftId }).catch(
      () => null
    );
    if (!alive(mine)) return;
    if (values) fill(values.form);
    checking.value = false;
  };

  const readDocument = async mine => {
    reading.value = 'reading';
    try {
      const data = await job('read', { draft_id: draftId });
      if (!alive(mine)) return;
      readDraft.value = data;
      fileNames.value = data.fileNames || [];
      readNotes.value = data.notes || [];
      ['name', 'document', 'birthDate'].forEach(key => {
        if (!data[key] || touched.has(key)) return;
        form[key] = formValues(docMaker.type, data)[key];
        learned.add(key);
      });
      reading.value = 'done';
    } catch (failed) {
      if (!alive(mine)) return;
      reading.value = 'failed';
      readNotes.value = [
        'Não deu para ler o documento. Preencha o nome e o CPF à mão.',
      ];
    }
  };

  const startContract = async mine => {
    const draft = await job('draft', { message_id: docMaker.messageId });
    if (!alive(mine)) return;
    draftId = draft.draft_id;
    const data = await job('contract', { draft_id: draftId });
    if (!alive(mine)) return;
    several.value = data.freight_id ? 0 : data.several;
    if (data.freight_id) docMaker.freightId = data.freight_id;
    known.value = data.stored;
    record.value = data.form;
    draftFiles.value = data.files || [];
    // Nothing is stored for a new client: every field counts as to be saved.
    stored.value = formValues(docMaker.type, data.stored || {});
    fill(data.form);
    docMaker.busy = true;
    readConversation(mine);
    if (draftFiles.value.length) readDocument(mine);
  };

  // "Fazer contrato" for a client whose contract is signed: another move or the
  // same one? Without asking, the new contract would write over the old freight.
  const freightInHand = () => {
    const move = newMoveOf(contact?.value);
    if (docMaker.freightId) return docMaker.freightId;
    if (move?.waiting) return move.freight.id;
    const all = readHubTrail(contact?.value)?.freights || [];
    const inHand =
      all.find(item => item.status === 'active') ||
      all.find(item => hubDoc(item, 'contract').state === 'signed');
    return inHand?.id || '';
  };
  const isSigned = id => {
    const freight = readHubTrail(contact?.value)?.freights.find(
      item => item.id === id
    );
    return hubDoc(freight, 'contract').state === 'signed';
  };

  const start = async () => {
    run += 1;
    const mine = run;
    clearInterval(clock);
    skipCheck?.(null);
    draftId = '';
    step.value = 'check';
    loading.value = true;
    loadError.value = '';
    error.value = '';
    working.value = '';
    signedMove.value = '';
    [stored, record, checks].forEach(item => {
      item.value = {};
    });
    [excluded, readNotes, fileNames, draftFiles, reached].forEach(item => {
      item.value = [];
    });
    [known, review, preview, pdf, progress, readDraft].forEach(item => {
      item.value = null;
    });
    checking.value = false;
    checkFailed.value = false;
    slow.value = false;
    seconds.value = 0;
    several.value = 0;
    reading.value = '';
    identity.value = { state: '' };
    touched.clear();
    learned.clear();
    accepted.clear();
    Object.keys(form).forEach(key => delete form[key]);
    Object.assign(options, { days: 3, emails: [], order: 'simultaneous' });
    Object.assign(emails, { saved: [], known: [], saving: false });
    const inHand = docMaker.type === 'contract' ? freightInHand() : '';
    if (inHand && !docMaker.sameMove && isSigned(inHand)) {
      signedMove.value = inHand;
      loading.value = false;
      return;
    }
    try {
      const move = newMoveOf(contact?.value);
      const isNewMove = move?.waiting && move.freight.id === inHand;
      if (isNewMove) docMaker.freightId = inHand;
      const fromChat =
        docMaker.type === 'contract' &&
        (docMaker.messageId || !docMaker.freightId || isNewMove);
      await (fromChat ? startContract(mine) : loadReview(mine));
    } catch (failed) {
      if (alive(mine)) loadError.value = hubReason(failed);
    } finally {
      if (alive(mine)) loading.value = false;
    }
  };

  // A mistake the hub points out takes the agent to where it is fixed.
  const show = failed => {
    if (failed.review) useReview(failed.review);
    error.value = hubReason(failed);
    if (failed.code === 'mudou' || failed.code === 'incompleto')
      step.value = 'check';
    if (failed.code === 'avisos' || failed.code === 'ja_enviado')
      step.value = 'pdf';
  };

  const save = async mine => {
    const keys = isNew.value
      ? Object.keys(form)
      : changedKeys(docMaker.type, form, stored.value);
    const newFiles = Boolean(draftId) && draftFiles.value.length > 0;
    if (!keys.length && !newFiles && docMaker.freightId) return;
    working.value = 'save';
    const values = valuesToSave(form, keys, record.value);
    if (draftId && record.value.notes) values.notes = record.value.notes;
    if (fileNames.value.length) values.fileNames = fileNames.value;
    const saved = await job('save', { draft_id: draftId || undefined, values });
    if (!alive(mine)) return;
    docMaker.freightId = saved.freight_id;
    draftId = '';
    draftFiles.value = [];
    stored.value = { ...form };
    touched.clear();
    learned.clear();
    if (saved.contact) onContact?.(saved.contact);
    if (saved.labels) onLabels?.(saved.labels);
  };

  // Before leaving for another window: what was typed goes to the hub.
  const saveNow = async () => {
    if (working.value) return false;
    const mine = run;
    error.value = '';
    try {
      await save(mine);
      return alive(mine);
    } catch (failed) {
      if (alive(mine)) show(failed);
      return false;
    } finally {
      if (alive(mine)) working.value = '';
    }
  };

  const verify = async mine => {
    identity.value = { state: 'reading' };
    try {
      const result = await job('verify');
      if (!alive(mine)) return;
      const nothing = !result.rows?.length;
      let state = result.mismatch ? 'differs' : 'ok';
      if (nothing) state = 'failed';
      identity.value = { ...result, state };
    } catch (failed) {
      if (alive(mine)) identity.value = { state: 'failed' };
    }
  };

  const draw = async () => {
    if (working.value) return;
    const mine = run;
    error.value = '';
    try {
      await save(mine);
      if (!alive(mine)) return;
      working.value = 'draw';
      const data = await job('preview');
      if (!alive(mine)) return;
      const file = await fetch(data.preview.url);
      if (!file.ok) throw new Error('O PDF não abriu agora. Tente de novo.');
      pdf.value = await file.blob();
      preview.value = data.preview;
      useReview(data.review);
      accepted.clear();
      options.days = options.days || data.review.deadline_days || 3;
      step.value = 'pdf';
      verify(mine);
    } catch (failed) {
      if (alive(mine)) show(failed);
    } finally {
      if (alive(mine)) working.value = '';
    }
  };

  const follow = async (mine, envelopeId) => {
    const limit = Date.now() + PROGRESS_LIMIT_MS;
    /* eslint-disable no-await-in-loop */
    while (alive(mine) && Date.now() < limit) {
      try {
        const { data } = await call('progress', { envelope_id: envelopeId });
        if (!alive(mine)) return;
        progress.value = { ...progress.value, ...data };
        if (data.contact) onContact?.(data.contact);
        if (data.error || data.job === 'completed') {
          docMaker.busy = false;
          return;
        }
      } catch (failed) {
        // One missed look changes nothing: the send goes on in the hub.
      }
      await wait(PROGRESS_POLL_MS);
    }
    /* eslint-enable no-await-in-loop */
    if (alive(mine)) {
      slow.value = true;
      docMaker.busy = false;
    }
  };

  const send = async () => {
    if (working.value) return;
    const mine = run;
    error.value = '';
    working.value = 'send';
    // The road opens at the click: the hub draws the document once more before
    // the first step, and that takes some seconds.
    progress.value = { job: 'preparing' };
    reached.value = [Date.now()];
    slow.value = false;
    step.value = 'track';
    try {
      const sent = await job('send', {
        seal: preview.value.seal,
        accepted: [...accepted],
        deadline_days: options.days,
        copy_emails: options.emails,
        signing_order:
          docMaker.type === 'inventory' ? options.order : undefined,
      });
      if (!alive(mine)) return;
      progress.value = {
        envelope_id: sent.envelope_id,
        deadline_at: sent.deadline_at,
        job: 'queued',
      };
      follow(mine, sent.envelope_id);
    } catch (failed) {
      if (!alive(mine)) return;
      progress.value = null;
      step.value = 'send';
      show(failed);
    } finally {
      if (alive(mine)) working.value = '';
    }
  };

  // Papers the client sent in the conversation, to attach to this freight.
  const chatFiles = ref(null);
  const loadChatFiles = async () => {
    const mine = run;
    chatFiles.value = null;
    const { data } = await call('files').catch(() => ({ data: { files: [] } }));
    if (alive(mine)) chatFiles.value = data.files;
  };
  // source: { message_id } or { file }, one chosen on the computer.
  const attach = async source => {
    if (working.value) return;
    const mine = run;
    working.value = 'attach';
    error.value = '';
    try {
      const draft = await job('draft', source);
      const read = await job('read', { draft_id: draft.draft_id }).catch(
        () => ({})
      );
      await job('save', {
        draft_id: draft.draft_id,
        document_type: 'inventory',
        values: { fileNames: read.fileNames || [] },
      });
      if (alive(mine)) await loadReview(mine);
    } catch (failed) {
      if (alive(mine)) error.value = hubReason(failed);
    } finally {
      if (alive(mine)) working.value = '';
    }
  };

  const attachFile = async file => {
    if (working.value) return;
    error.value = '';
    try {
      await attach({ file: await prepareClientDocument(file) });
    } catch (failed) {
      error.value =
        failed?.message === 'TOO_BIG'
          ? 'Este PDF passa de 10 MB. Mande uma foto ou um PDF menor.'
          : 'Este arquivo não abriu. Use PDF, JPG ou PNG.';
    }
  };

  const toggleFile = id => {
    excluded.value = excluded.value.includes(id)
      ? excluded.value.filter(item => item !== id)
      : [...excluded.value, id];
  };
  const pendingNotices = computed(
    () => notices.value.filter(item => !accepted.has(item.id)).length
  );
  const canGoToSend = computed(
    () =>
      !live.value &&
      !pendingNotices.value &&
      identity.value.state !== 'reading' &&
      (!['differs', 'failed'].includes(identity.value.state) ||
        accepted.has('identity'))
  );
  // The value of the paper goes to the form, in the way the field is written.
  const useRead = (key, value) =>
    edit(key, formValues(docMaker.type, { [key]: value })[key] ?? value);
  const useIdentity = () => {
    (identity.value.rows || [])
      .filter(row => !row.same)
      .forEach(row => useRead(row.key, row.read));
    step.value = 'check';
  };

  const saveEmails = async list => {
    if (emails.saving) return false;
    emails.saving = true;
    try {
      const { data } = await call('copy_emails', { emails: list });
      emails.known = [...new Set([...emails.known, ...emails.saved])];
      emails.saved = data.copy_emails;
      return true;
    } catch (failed) {
      return false;
    } finally {
      emails.saving = false;
    }
  };

  const papers = computed(() =>
    draftFiles.value.length
      ? [
          ...draftPapers(
            draftFiles.value,
            reading.value,
            readNotes.value,
            readDraft.value
          ),
          ...(review.value?.files || []),
        ]
      : review.value?.files || []
  );
  const stepDone = computed(() => stepIndex(progress.value));
  watch(stepDone, value => {
    const now = Date.now();
    reached.value = Array.from(
      { length: value + 1 },
      (_, index) => reached.value[index] || now
    );
  });

  watch(() => docMaker.request, start, { immediate: true });
  onBeforeUnmount(() => {
    run += 1;
    clearInterval(clock);
    skipCheck?.(null);
  });

  return {
    accepted,
    attach,
    attachFile,
    canGoToSend,
    changed,
    chatFiles,
    checkFailed,
    checking,
    checks,
    draftFiles,
    draw,
    edit,
    emails,
    error,
    excluded,
    form,
    holding,
    identity,
    isNew,
    known,
    live,
    loadChatFiles,
    loadError,
    loading,
    notices,
    options,
    papers,
    pdf,
    pendingNotices,
    preview,
    progress,
    reached,
    readNotes,
    readPaper,
    reading,
    review,
    saveEmails,
    saveNow,
    seconds,
    send,
    several,
    signedMove,
    skip: () => skipCheck?.(null),
    slow,
    start,
    step,
    stepDone,
    stored,
    toggleFile,
    touched,
    undo,
    useIdentity,
    useRead,
    working,
  };
}

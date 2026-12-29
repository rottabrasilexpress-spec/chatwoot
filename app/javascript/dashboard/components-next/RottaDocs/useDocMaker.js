import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { docMaker } from 'dashboard/helper/docMaker';
import {
  hubDoc,
  isProfileFreight,
  newMoveOf,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';
import { hubReason, waitHubJob } from 'dashboard/helper/hubJob';
import { prepareClientDocument } from '../RottaHub/inventoryDocs';
import {
  changedKeys,
  fieldsFor,
  formValues,
  holdsBack,
  stepIndex,
  unnamedServices,
  valuesToSave,
} from './docFields';
import { draftPapers } from './docPapers';
import { SERVICES, toContract } from 'dashboard/helper/rottaServices';
import { formatMoney } from 'dashboard/helper/driverGroup';

export const STEPS = ['check', 'pdf', 'send', 'track'];
const CHECK_POLL_MS = 2000;
const CHECK_LIMIT_MS = 300000;
// How often a finished check looks whether the window is free to change.
const FREE_POLL_MS = 300;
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
  collection_window: 'collectionWindow',
  delivery_date: 'deliveryDate',
  freight_value: 'freightValue',
  items: 'inventoryRaw',
};

const WINDOW_LINE = /^Janela de coleta: (.*)$/m;
const SERVICE_LINES = /^(?:Montagem|Desmontagem): .*\n?/gm;

// The move profile and the contract say the same: what the team typed in the
// profile comes to the contract. By field of the form.
const PROFILE_FIELDS = Object.fromEntries([
  ...SERVICES.map(({ key, form }) => [
    form,
    { key, read: value => toContract(key, value) },
  ]),
  // "6000" typed in the profile is six thousand, not sixty with cents.
  ['freightValue', { key: 'budget_value', read: formatMoney, money: true }],
]);
// Of the driver's papers, only what he gets comes from the profile.
const DRIVER_FIELDS = {
  driverCost: {
    key: 'driver_value',
    read: formatMoney,
    money: true,
    always: true,
  },
};
const READ_AGAIN_MS = 45000;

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
  // Already saved from here: a late reading does not write over it.
  const settled = new Set();
  const review = ref(null);
  const excluded = ref([]);
  const checks = ref({});
  const checking = ref(false);
  const checkFailed = ref(false);
  // When the check shown was made; the newer messages are read behind it.
  const checkedAt = ref('');
  const isDraft = ref(false);
  const searching = ref(false);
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
  const fill = (values, { late = false } = {}) => {
    Object.entries(formValues(docMaker.type, values)).forEach(
      ([key, value]) => {
        if (touched.has(key) || learned.has(key)) return;
        if (late && settled.has(key)) return;
        form[key] = value;
      }
    );
  };
  // The pickup window is the chat's own: the hub only gets it in the notes.
  const withWindow = data => ({
    ...data,
    collectionWindow:
      String(data?.notes || '').match(WINDOW_LINE)?.[1] ||
      contact?.value?.custom_attributes?.rotta_move_profile
        ?.collection_window ||
      form.collectionWindow ||
      '',
  });
  const profileNow = () => {
    const attributes = contact?.value?.custom_attributes || {};
    return {
      values: attributes.rotta_move_profile || {},
      typed: attributes.rotta_profile_typed || {},
    };
  };
  // What is signed or waiting for the signature stays as it went out.
  const followsProfile = () => {
    if (live.value) return false;
    if (!isProfileFreight(contact?.value, docMaker.freightId)) return false;
    const freight = readHubTrail(contact?.value)?.freights.find(
      item => item.id === docMaker.freightId
    );
    return !['sent', 'viewed', 'signed'].includes(
      hubDoc(freight, docMaker.type).state
    );
  };
  const profileFields = () =>
    docMaker.type === 'contract' ? PROFILE_FIELDS : DRIVER_FIELDS;
  const withProfile = data => {
    if (!followsProfile()) return data;
    const { values, typed } = profileNow();
    const mine = Object.entries(profileFields())
      .filter(
        ([, { key, read, money, always }]) =>
          (always || typed[key]) &&
          String((money ? read(values[key]) : values[key]) ?? '') !== ''
      )
      .map(([field, { key, read }]) => [field, read(values[key])]);
    return { ...data, ...Object.fromEntries(mine) };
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
    const values = withWindow(data.form);
    stored.value = formValues(docMaker.type, values);
    fill(withProfile(values));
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
    const began = Date.now();
    const read = () => job('read_file', { file_id: id });
    try {
      // One miss is common with a busy AI: looked at again before saying so.
      const data = await read().catch(failed => {
        if (!alive(mine) || Date.now() - began > READ_AGAIN_MS) throw failed;
        return read();
      });
      if (alive(mine)) setReading(id, data.reading);
    } catch (failed) {
      if (!alive(mine)) return;
      setReading(id, {
        ...empty,
        status: 'failed',
        notes: [
          'A leitura não terminou agora. O que já está preenchido continua valendo: confira pela imagem ou toque em “Ler de novo”.',
        ],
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

  const showRows = rows => {
    checks.value = Object.fromEntries(
      rows.map(row => [CHECKED[row.key] || row.key, row])
    );
  };
  // What a check that ended late changes: nothing while the window is saving or
  // drawing, nor after the document left. If the PDF was already drawn, the
  // agent goes back to see what is different.
  const fillLate = async (mine, values) => {
    /* eslint-disable no-await-in-loop */
    while (alive(mine) && working.value) await wait(FREE_POLL_MS);
    /* eslint-enable no-await-in-loop */
    if (!alive(mine) || step.value === 'track') return;
    const before = { ...form };
    fill(withProfile(withWindow(values)), { late: true });
    const news = changedKeys(docMaker.type, form, before);
    if (step.value === 'check' || !news.length) return;
    const names = fieldsFor(docMaker.type)
      .filter(field => news.includes(field.key))
      .map(field => field.label);
    step.value = 'check';
    error.value = `A IA terminou de ler as mensagens novas e mudou: ${names.join(', ')}. Confira e veja o PDF de novo.`;
  };

  // The AI reads the whole conversation behind the window. What it had already
  // checked shows at once, and nobody waits for the rest.
  const readConversation = async mine => {
    checking.value = true;
    const started = Date.now();
    const id = draftId;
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
        if (answer.result && !checkedAt.value && alive(mine)) {
          showRows(answer.result.fields || []);
          checkedAt.value = answer.prechecked_at || '';
        }
        await wait(CHECK_POLL_MS);
      }
      /* eslint-enable no-await-in-loop */
      return null;
    };
    const rows = await read().catch(() => null);
    if (!alive(mine)) return;
    if (rows) showRows(rows);
    checkFailed.value = !rows && !checkedAt.value;
    const values = rows
      ? await job('contract', { draft_id: id }).catch(() => null)
      : null;
    if (values && alive(mine)) await fillLate(mine, values.form);
    if (alive(mine)) checking.value = false;
  };

  const useReading = data => {
    readDraft.value = data;
    fileNames.value = data.fileNames || [];
    readNotes.value = data.notes || [];
    ['name', 'document', 'birthDate'].forEach(key => {
      if (!data[key] || touched.has(key)) return;
      form[key] = formValues(docMaker.type, data)[key];
      learned.add(key);
    });
    reading.value = 'done';
  };
  const readDocument = async mine => {
    const id = draftId;
    reading.value = 'reading';
    try {
      const data = await job('read', { draft_id: id });
      if (alive(mine) && id === draftId) useReading(data);
    } catch (failed) {
      if (!alive(mine) || id !== draftId) return;
      reading.value = 'failed';
      readNotes.value = [
        'Não deu para ler o documento. Preencha o nome e o CPF à mão.',
      ];
    }
  };

  // The client's document enters a contract not saved yet: what was read on a
  // previous one leaves, so two people never mix.
  const takePaper = async (mine, id, read = null) => {
    const data = await job('contract', { draft_id: id });
    if (!alive(mine)) return;
    draftId = id;
    learned.forEach(key => {
      form[key] = formValues(docMaker.type, data.form)[key];
    });
    learned.clear();
    draftFiles.value = data.files || [];
    if (read) useReading(read);
    else await readDocument(mine);
  };

  // Not recognised yet (an older conversation): the server looks among what the
  // client sent while the window is already in use.
  const findPaper = async mine => {
    searching.value = true;
    const id = draftId;
    const found = await job('find_paper').catch(() => null);
    if (!alive(mine)) return;
    const free = id === draftId && !draftFiles.value.length && !working.value;
    if (found?.paper && free)
      await takePaper(mine, found.paper.draft_id, found.paper.reading).catch(
        () => null
      );
    if (alive(mine)) searching.value = false;
  };

  const startContract = async mine => {
    const ahead = docMaker.conversationId
      ? await call('paper', { message_id: docMaker.messageId || undefined })
          .then(({ data }) => data)
          .catch(() => null)
      : null;
    if (!alive(mine)) return;
    const messageId =
      docMaker.messageId || ahead?.paper?.message_ids?.at(-1) || null;
    const open = async paper => {
      const id =
        paper?.draft_id ||
        (await job('draft', { message_id: messageId })).draft_id;
      return { id, data: await job('contract', { draft_id: id }) };
    };
    // A draft prepared days ago may have expired in the hub: start another.
    let paper = ahead?.paper;
    const { id, data } = await open(paper).catch(failed => {
      if (!paper) throw failed;
      paper = null;
      return open(null);
    });
    if (!alive(mine)) return;
    draftId = id;
    isDraft.value = true;
    several.value = data.freight_id ? 0 : data.several;
    if (data.freight_id) docMaker.freightId = data.freight_id;
    known.value = data.stored;
    record.value = data.form;
    draftFiles.value = data.files || [];
    // Nothing is stored for a new client: every field counts as to be saved.
    stored.value = formValues(
      docMaker.type,
      data.stored ? withWindow({ ...data.stored, notes: '' }) : {}
    );
    fill(withProfile(withWindow(data.form)));
    docMaker.busy = true;
    readConversation(mine);
    if (paper?.reading) useReading(paper.reading);
    else if (draftFiles.value.length) readDocument(mine);
    else if (ahead?.search) findPaper(mine);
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
    checkedAt.value = '';
    isDraft.value = false;
    searching.value = false;
    settled.clear();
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
      : [
          ...new Set([
            ...changedKeys(docMaker.type, form, stored.value),
            // Taken out here, though the list was already empty in the hub.
            ...unnamedServices(form, record.value).filter(key =>
              touched.has(key)
            ),
          ]),
        ];
    const newFiles = Boolean(draftId) && draftFiles.value.length > 0;
    if (!keys.length && !newFiles && docMaker.freightId) return;
    working.value = 'save';
    const values = valuesToSave(form, keys, record.value);
    if (draftId && record.value.notes)
      values.notes = record.value.notes
        .replace(WINDOW_LINE, () =>
          form.collectionWindow
            ? `Janela de coleta: ${form.collectionWindow.replace(/\s+/g, ' ')}`
            : ''
        )
        // The services have their own place: here they would be the old ones.
        .replace(SERVICE_LINES, '')
        .trim();
    if (fileNames.value.length) values.fileNames = fileNames.value;
    const saved = await job('save', { draft_id: draftId || undefined, values });
    if (!alive(mine)) return;
    docMaker.freightId = saved.freight_id;
    draftId = '';
    isDraft.value = false;
    draftFiles.value = [];
    stored.value = { ...form };
    record.value = { ...record.value, ...values };
    [...touched, ...learned].forEach(key => settled.add(key));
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
      if (isDraft.value) {
        if (alive(mine)) await takePaper(mine, draft.draft_id);
        return;
      }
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

  // Changed in the profile with the contract open: it follows at once.
  watch(
    () => JSON.stringify(profileNow()),
    (now, before) => {
      if (loading.value || working.value || step.value === 'track') return;
      if (!followsProfile()) return;
      const [next, old] = [JSON.parse(now), JSON.parse(before)];
      const typedNow = Object.entries(profileFields()).filter(
        ([field, { key }]) =>
          next.typed[key] !== old.typed[key] &&
          !touched.has(field) &&
          String(next.values[key] ?? '') !== ''
      );
      const fields = formValues(
        docMaker.type,
        Object.fromEntries(
          typedNow.map(([field, { key, read }]) => [
            field,
            read(next.values[key]),
          ])
        )
      );
      const news = changedKeys(docMaker.type, form, {
        ...form,
        ...Object.fromEntries(
          typedNow.map(([field]) => [field, fields[field]])
        ),
      });
      if (!news.length) return;
      news.forEach(field => {
        form[field] = fields[field];
      });
      if (step.value === 'check') return;
      step.value = 'check';
      error.value =
        'O perfil da mudança mudou agora. Confira os dados e veja o PDF de novo.';
    }
  );
  watch(() => docMaker.request, start, { immediate: true });
  onBeforeUnmount(() => {
    run += 1;
  });

  return {
    accepted,
    attach,
    attachFile,
    canGoToSend,
    changed,
    chatFiles,
    checkFailed,
    checkedAt,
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
    isDraft,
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
    record,
    review,
    saveEmails,
    saveNow,
    searching,
    send,
    several,
    signedMove,
    slow,
    start,
    step,
    stepDone,
    stored,
    toggleFile,
    touched,
    undo,
    followsProfile,
    useIdentity,
    useRead,
    working,
  };
}

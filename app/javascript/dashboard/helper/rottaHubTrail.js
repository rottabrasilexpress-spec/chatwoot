// Reads the hub signature trail mirrored on the contact by RottaHub::TrailStore
// (custom_attributes.rotta_hub) and builds the deep links into the hub.

export const HUB_ATTRIBUTE = 'rotta_hub';
export const HUB_DOC_KEYS = ['contract', 'service_order', 'inventory'];
export const HUB_WINDOW = 'rotta-hub';

const HUB_TABS = {
  contract: 'contrato',
  service_order: 'os',
  inventory: 'inventario',
  payment: 'financeiro',
};

const TONES = {
  signed: 'signed',
  // "Sinal pago" and "voltou para pendente" in the update pop-ups.
  paid: 'signed',
  reopened: 'waiting',
  partial: 'partial',
  sending: 'waiting',
  sent: 'waiting',
  viewed: 'waiting',
  refused: 'alert',
  expired: 'alert',
  failed: 'alert',
  canceled: 'idle',
  archived: 'idle',
  missing: 'idle',
};

export const hubTone = state => TONES[state] || 'idle';

export const readHubTrail = contact => {
  const value = contact?.custom_attributes?.[HUB_ATTRIBUTE];
  if (!value || typeof value !== 'object') return null;
  return {
    linked: value.linked === true,
    hubUrl: String(value.hub_url || '').replace(/\/+$/, ''),
    syncedAt: value.synced_at || null,
    freights: Array.isArray(value.freights) ? value.freights : [],
  };
};

// Area code + last eight digits: +55 and the mobile ninth digit do not matter.
export const hubPhoneKey = value => {
  let digits = String(value || '').replace(/\D/g, '');
  if (digits.length >= 12 && digits.startsWith('55')) digits = digits.slice(2);
  if (digits.length < 10 || digits.length > 11) return '';
  return `${digits.slice(0, 2)}${digits.slice(-8)}`;
};

export const formatHubPhone = value => {
  let digits = String(value || '').replace(/\D/g, '');
  if (digits.length >= 12 && digits.startsWith('55')) digits = digits.slice(2);
  if (digits.length === 11)
    return `(${digits.slice(0, 2)}) ${digits.slice(2, 7)}-${digits.slice(7)}`;
  if (digits.length === 10)
    return `(${digits.slice(0, 2)}) ${digits.slice(2, 6)}-${digits.slice(6)}`;
  return '';
};

// The customer's invitation went to a WhatsApp that is not this
// conversation's. Canceled and archived documents no longer matter.
export const hubWrongNumber = (doc, contactPhone) => {
  if (!doc || ['missing', 'canceled', 'archived'].includes(doc.state))
    return null;
  const signer = (doc.signers || []).find(item => item.role === 'customer');
  const sentKey = hubPhoneKey(signer?.phone);
  const contactKey = hubPhoneKey(contactPhone);
  if (!sentKey || !contactKey || sentKey === contactKey) return null;
  return {
    sent: formatHubPhone(signer.phone),
    contact: formatHubPhone(contactPhone),
  };
};

export const hubDoc = (freight, key) =>
  freight?.docs?.[key] || { state: 'missing', signers: [] };

// A contract out for signature (or signed) closes the deal, whoever sent it:
// the chat, the hub or ClickSign. An inventory or service order already sent
// says the same. The chat must not depend on somebody adding the label.
const CONTRACT_CLOSES = ['sending', 'sent', 'viewed', 'partial', 'signed'];
const NEVER_SENT = ['missing', 'archived'];
export const hubFreightClosed = freight =>
  freight?.status !== 'canceled' &&
  (CONTRACT_CLOSES.includes(hubDoc(freight, 'contract').state) ||
    ['inventory', 'service_order'].some(
      key => !NEVER_SENT.includes(hubDoc(freight, key).state)
    ));

// Something was already made for this move: only then another one can begin.
export const wasUsed = freight =>
  HUB_DOC_KEYS.some(key => !NEVER_SENT.includes(hubDoc(freight, key).state));

// 1 on the client's first move; the hub counts the ones that happened.
export const moveNumber = freight => freight?.number || 1;

// The move started with "Novo transporte" (RottaHub::NewMove). `waiting`: its
// contract was not made yet.
export const newMoveOf = contact => {
  const id = contact?.custom_attributes?.rotta_moves?.current?.freight_id;
  const freight =
    id && readHubTrail(contact)?.freights.find(item => item.id === id);
  const waiting = !wasUsed(freight);
  return freight
    ? {
        freight,
        waiting,
        // Once its contract was filled in, the dates are already of this move.
        canUndo:
          waiting && !contact.custom_attributes.rotta_moves.current.calendar,
      }
    : null;
};

// The profile of one freight: a previous move keeps its own copy.
export const freightProfile = (contact, freightId) => {
  const attributes = contact?.custom_attributes || {};
  const { current, past } = attributes.rotta_moves || {};
  const old =
    current && current.freight_id !== freightId
      ? [...(past || [])].reverse().find(item => item.freight_id === freightId)
      : null;
  return (old ? old.profile : attributes.rotta_move_profile) || {};
};
export const isPreviousMove = (contact, freightId) => {
  const current = contact?.custom_attributes?.rotta_moves?.current;
  return Boolean(current && freightId && current.freight_id !== freightId);
};

// The freights the client's profile talks about: with a new move, only it.
export const profileFreights = contact => {
  const move = newMoveOf(contact);
  if (move) return [move.freight];
  const all = contact?.custom_attributes?.rotta_hub?.freights || [];
  return all.filter(item => item.status !== 'canceled');
};

export const hubSteps = freight =>
  HUB_DOC_KEYS.map(key => ({ key, doc: hubDoc(freight, key) }));

// A segment of the route is travelled once the stop before it is signed.
export const hubSegmentDone = (steps, index) =>
  steps[index - 1]?.doc?.state === 'signed';

export const hubDocUrl = (hubUrl, freightId, key) => {
  if (!hubUrl) return '';
  const query = new URLSearchParams({ tab: HUB_TABS[key] || 'assinaturas' });
  if (freightId) query.set('freight', freightId);
  return `${hubUrl}/?${query.toString()}`;
};

const focusHubWindow = hubWindow => {
  if (!hubWindow) return;
  try {
    hubWindow.opener = null;
  } catch (error) {
    // The window already shows the hub (another origin): nothing to detach.
  }
  hubWindow.focus();
};

// Always the same tab, so the hub is not opened again for every click.
export const openHub = url => {
  if (!url) return;
  focusHubWindow(window.open(url, HUB_WINDOW));
};

const PROGRESS_STYLE = `
  *{box-sizing:border-box}
  body{margin:0;min-height:100vh;display:grid;place-items:center;padding:16px;
    background:#3f4144;font-family:Inter,system-ui,-apple-system,'Segoe UI',Roboto,sans-serif;color:#191c1e}
  .card{position:relative;width:100%;max-width:24rem;overflow:hidden;border-radius:12px;background:#fff;
    padding:20px;box-shadow:0 25px 50px -12px rgba(0,0,0,.45)}
  @media (min-width:640px){.card{padding:24px}}
  .bar{position:absolute;inset:0 0 auto 0;height:4px;overflow:hidden;background:#ffedd5}
  .bar i{display:block;height:100%;width:33%;background:#ea580c;animation:slide 1.4s ease-in-out infinite}
  h1{margin:0;font-size:18px;font-weight:900}
  p{margin:4px 0 0;font-size:14px;line-height:1.45;color:#43474e}
  ol{margin:16px 0 0;padding:0;list-style:none;display:grid;gap:10px}
  li{display:flex;align-items:center;gap:12px;font-size:14px;color:#74777f}
  li.active{color:#191c1e;font-weight:700}
  li span{flex-shrink:0;width:20px;height:20px;border-radius:50%;border:2px solid #c4c6cf}
  li.active span{border-color:#fed7aa;border-top-color:#ea580c;animation:spin .8s linear infinite}
  @keyframes slide{from{transform:translateX(-100%)}to{transform:translateX(300%)}}
  @keyframes spin{to{transform:rotate(360deg)}}
  @media (prefers-reduced-motion:reduce){.bar i{animation:none;width:100%;opacity:.6}li.active span{animation:none}}
`;

// Draws the "Fazer contrato" progress card in the tab reserved for the hub,
// so it never sits blank while the draft is prepared. Only a tab that is
// still empty is drawn on: a hub tab already open is left untouched.
export const writeHubProgress = (
  hubWindow,
  { title, message, steps, step }
) => {
  try {
    if (!hubWindow || hubWindow.closed) return false;
    if (hubWindow.location.href !== 'about:blank') return false;
    const doc = hubWindow.document;
    const meta = doc.createElement('meta');
    meta.name = 'viewport';
    meta.content = 'width=device-width, initial-scale=1';
    const style = doc.createElement('style');
    style.textContent = PROGRESS_STYLE;
    doc.head.replaceChildren(meta, style);
    doc.title = title;
    const card = doc.createElement('main');
    card.className = 'card';
    card.setAttribute('role', 'status');
    card.setAttribute('aria-live', 'polite');
    const bar = doc.createElement('div');
    bar.className = 'bar';
    bar.append(doc.createElement('i'));
    const heading = doc.createElement('h1');
    heading.textContent = title;
    const text = doc.createElement('p');
    text.textContent = message;
    const list = doc.createElement('ol');
    steps.forEach((label, index) => {
      const item = doc.createElement('li');
      if (index === step) item.className = 'active';
      const mark = doc.createElement('span');
      mark.setAttribute('aria-hidden', 'true');
      item.append(mark, doc.createTextNode(label));
      list.append(item);
    });
    card.append(bar, heading, text, list);
    doc.body.replaceChildren(card);
    return true;
  } catch (error) {
    return false;
  }
};

// Opened during the click, navigated once the async URL is known, so the
// browser does not treat it as an unrequested popup.
export const reserveHubWindow = () => {
  const hubWindow = window.open('', HUB_WINDOW);
  focusHubWindow(hubWindow);
  return {
    progress(content) {
      return writeHubProgress(hubWindow, content);
    },
    go(url) {
      if (hubWindow && !hubWindow.closed) hubWindow.location.href = url;
      else openHub(url);
    },
    release() {
      try {
        if (hubWindow?.location.href === 'about:blank') hubWindow.close();
      } catch (error) {
        // Already on the hub: leave the tab as it is.
      }
    },
  };
};

const pad = value => String(value).padStart(2, '0');

export const hubDayLabel = value => {
  if (!value) return '';
  const match = String(value).match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (match) return `${match[3]}/${match[2]}`;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}`;
};

export const hubTimeLabel = value => {
  if (!value) return '';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  return `${pad(date.getHours())}:${pad(date.getMinutes())}`;
};

// The move profile talks about one freight. With two moves going on, a document
// of the other one neither takes from the profile nor writes to it.
export const isProfileFreight = (contact, freightId) => {
  if (!freightId) return true;
  const current = contact?.custom_attributes?.rotta_moves?.current?.freight_id;
  if (current) return current === freightId;
  const active = (readHubTrail(contact)?.freights || []).filter(
    item => item.status === 'active'
  );
  return !active.some(item => item.id !== freightId);
};

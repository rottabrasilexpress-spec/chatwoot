// Reads the hub signature trail mirrored on the contact by RottaHub::TrailStore
// (custom_attributes.rotta_hub) and builds the deep links into the hub.

export const HUB_ATTRIBUTE = 'rotta_hub';
export const HUB_DOC_KEYS = ['contract', 'service_order', 'inventory'];
export const HUB_WINDOW = 'rotta-hub';

const HUB_TABS = {
  contract: 'contrato',
  service_order: 'os',
  inventory: 'inventario',
};

const TONES = {
  signed: 'signed',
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

export const hubDoc = (freight, key) =>
  freight?.docs?.[key] || { state: 'missing', signers: [] };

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

// Opened during the click, navigated once the async URL is known, so the
// browser does not treat it as an unrequested popup.
export const reserveHubWindow = () => {
  const hubWindow = window.open('', HUB_WINDOW);
  focusHubWindow(hubWindow);
  return {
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

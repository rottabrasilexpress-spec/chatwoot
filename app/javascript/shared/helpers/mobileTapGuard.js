// Phone taps around open menus, as in native apps:
// - a tap outside an open menu or pop-up only closes it. Without this the
//   same tap also reached what was underneath (a conversation opened while
//   the user only meant to close the Labels menu);
// - if the pop-up does not close on an outside tap, the tap goes through as
//   usual a moment later, so nothing gets stuck;
// - menus anchored near the edge are pulled back inside the screen.

const PHONE_QUERY = '(max-width: 767px)';
const MIN_Z_INDEX = 20;
const EDGE = 8;
const REPLAY_DELAY = 90;
const ARMED_FOR_MS = 1200;

const isPhone = win => win.matchMedia?.(PHONE_QUERY).matches;

const isShown = (el, win) => {
  if (!el.isConnected) return false;
  const style = win.getComputedStyle(el);
  if (
    style.display === 'none' ||
    style.visibility === 'hidden' ||
    style.pointerEvents === 'none' ||
    (style.opacity !== '' && Number(style.opacity) === 0)
  )
    return false;
  const rect = el.getBoundingClientRect();
  return (
    rect.width >= 80 &&
    rect.height >= 40 &&
    rect.right > 0 &&
    rect.bottom > 0 &&
    rect.left < win.innerWidth &&
    rect.top < win.innerHeight
  );
};

// Toasts and live regions never hold a tap back.
const isNotice = el =>
  !!el.closest('[role="alert"], [role="status"], [aria-live]');

// Floating layers: positioned above the page and visible on screen.
export const findOpenLayers = (doc = document) => {
  const win = doc.defaultView;
  const layers = [];
  const all = doc.body?.getElementsByTagName('*') || [];
  for (let i = 0; i < all.length; i += 1) {
    const el = all[i];
    const style = win.getComputedStyle(el);
    const positioned =
      style.position === 'absolute' || style.position === 'fixed';
    if (
      positioned &&
      Number.parseInt(style.zIndex, 10) >= MIN_Z_INDEX &&
      !layers.some(layer => layer.contains(el)) &&
      !isNotice(el) &&
      isShown(el, win)
    ) {
      layers.push(el);
    }
  }
  return layers;
};

const isInside = (layers, target) =>
  target instanceof Node && layers.some(layer => layer.contains(target));

// Pulls a menu that opened past the screen edge back into view.
export const keepInsideScreen = (el, win = window) => {
  const current = Number.parseFloat(el.dataset.rottaShift || '0');
  const rect = el.getBoundingClientRect();
  const left = rect.left - current;
  const right = rect.right - current;
  const maxWidth = win.innerWidth - EDGE * 2;
  let shift = 0;
  if (right - left > maxWidth && (left < 0 || right > win.innerWidth)) {
    el.style.maxWidth = `${maxWidth}px`;
    shift = EDGE - left;
  } else if (left < 0) {
    shift = EDGE - left;
  } else if (right > win.innerWidth) {
    shift = win.innerWidth - EDGE - right;
  }
  if (Math.abs(shift - current) < 1) return;
  el.dataset.rottaShift = String(shift);
  el.style.translate = shift ? `${shift}px 0` : '';
};

// Drawers and full-screen sheets slide in on purpose: leave them alone.
const isPanel = (el, win) => {
  const rect = el.getBoundingClientRect();
  return (
    rect.height >= win.innerHeight * 0.8 || rect.width >= win.innerWidth - 1
  );
};

const fitOpenLayers = win => {
  findOpenLayers(win.document).forEach(layer => {
    if (!isPanel(layer, win)) keepInsideScreen(layer, win);
  });
};

// Where a layer is and how opaque: a closing one slides or fades away.
const snapshot = (el, win) => {
  const rect = el.getBoundingClientRect();
  const { opacity } = win.getComputedStyle(el);
  return `${Math.round(rect.left)},${Math.round(rect.top)},${opacity}`;
};

export const installMobileTapGuard = (win = window) => {
  if (!win?.document || win.rottaTapGuard) return;
  win.rottaTapGuard = true;
  const doc = win.document;
  let armed = null;
  let replaying = false;

  win.addEventListener(
    'pointerdown',
    event => {
      armed = null;
      if (replaying || !isPhone(win)) return;
      const layers = findOpenLayers(doc);
      if (layers.length && !isInside(layers, event.target)) {
        armed = {
          layers,
          at: Date.now(),
          shapes: layers.map(layer => snapshot(layer, win)),
        };
      }
    },
    { capture: true, passive: true }
  );

  // On the document, so the menus' own outside-click handlers (on the
  // window) have already closed them when the tap is held back here.
  doc.addEventListener(
    'click',
    event => {
      if (replaying) return;
      const state = armed;
      armed = null;
      if (state && Date.now() - state.at < ARMED_FOR_MS) {
        if (isInside(state.layers, event.target)) return;
        event.preventDefault();
        event.stopPropagation();
        const { target } = event;
        win.setTimeout(() => {
          const stillOpen = state.layers.some(
            (layer, index) =>
              isShown(layer, win) &&
              snapshot(layer, win) === state.shapes[index]
          );
          if (!stillOpen || !target.isConnected) return;
          // The pop-up stays open by design: let the tap through.
          replaying = true;
          try {
            target.closest('input, textarea, [contenteditable]')?.focus();
            target.click();
          } finally {
            replaying = false;
          }
        }, REPLAY_DELAY);
        return;
      }
      if (isPhone(win)) {
        // A menu may have just opened from this tap: keep it on screen.
        win.setTimeout(() => fitOpenLayers(win), 60);
        win.setTimeout(() => fitOpenLayers(win), 320);
      }
    },
    true
  );
};

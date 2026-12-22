import { computed, onBeforeUnmount, reactive, ref, shallowRef } from 'vue';

// A macOS-style window over the dashboard: moves by its title bar and
// resizes by any edge or corner. On small screens it fills the screen.
const MARGIN = 12;
const SMALL_SCREEN = 720;
// What must stay on screen when a window is dragged past an edge: enough of
// the title bar to grab it back, as on macOS.
const GRAB = 140;
const BAR = 56;
// Room left above and below a window that follows its content, so it can be
// dragged in every direction.
const FIT_MARGIN = 32;
const SIDE_MARGIN = 20;
const SIDE_TOP = 68;
const SIDE_BOTTOM = 196;
const SIDE_SHORTEST = 480;

export const RESIZE_EDGES = ['n', 's', 'e', 'w', 'ne', 'nw', 'se', 'sw'];

// With two windows open, the last one touched stays in front.
const FRONT = 70;
const frontWindow = shallowRef(null);

// side: opens against the right edge instead of the middle. storageKey keeps
// where the person left it.
export function useFloatingWindow({
  width,
  height,
  minWidth,
  minHeight,
  side = false,
  storageKey = '',
}) {
  const frame = reactive({ x: 0, y: 0, w: 0, h: 0 });
  const maximized = ref(false);
  const dragging = ref(false);
  const viewport = reactive({ w: window.innerWidth, h: window.innerHeight });
  const isSmallScreen = computed(() => viewport.w < SMALL_SCREEN);
  let gesture = null;
  const id = Symbol('window');
  const bringToFront = () => {
    frontWindow.value = id;
  };
  bringToFront();

  const between = (value, low, high) =>
    Math.min(Math.max(value, low), Math.max(low, high));
  const clamp = () => {
    frame.w = Math.min(Math.max(frame.w, minWidth), viewport.w - MARGIN * 2);
    frame.h = Math.min(Math.max(frame.h, minHeight), viewport.h - MARGIN * 2);
    frame.x = between(frame.x, MARGIN, viewport.w - frame.w - MARGIN);
    frame.y = between(frame.y, MARGIN, viewport.h - frame.h - MARGIN);
  };
  const keepReachable = () => {
    frame.x = between(frame.x, GRAB - frame.w, viewport.w - GRAB);
    frame.y = between(frame.y, MARGIN, viewport.h - BAR);
  };
  const center = () => {
    frame.w = Math.min(width, viewport.w - MARGIN * 2);
    frame.h = Math.min(height, viewport.h - MARGIN * 2);
    frame.x = Math.round((viewport.w - frame.w) / 2);
    frame.y = Math.round((viewport.h - frame.h) / 2);
    clamp();
  };
  const savedFrame = () => {
    try {
      const saved = JSON.parse(window.localStorage.getItem(storageKey));
      return ['x', 'y', 'w', 'h'].every(key => Number.isFinite(saved?.[key]))
        ? saved
        : null;
    } catch {
      return null;
    }
  };
  center();
  const saved = storageKey ? savedFrame() : null;
  if (saved) Object.assign(frame, saved);
  else if (side) {
    // Between the header and the message field: neither gets covered.
    frame.h = Math.min(
      frame.h,
      Math.max(SIDE_SHORTEST, viewport.h - SIDE_TOP - SIDE_BOTTOM)
    );
    frame.x = viewport.w - frame.w - SIDE_MARGIN;
    frame.y = SIDE_TOP;
  }
  if (saved || side) clamp();

  // Until the person moves or resizes it, the window can follow its content:
  // no empty space below a short one, no scrolling when a long one would fit.
  let touched = false;
  let fitted = false;
  const fitHeight = contentHeight => {
    if (touched || !contentHeight) return;
    frame.h = Math.min(Math.ceil(contentHeight), viewport.h - FIT_MARGIN * 2);
    clamp();
    if (!fitted) frame.y = Math.round((viewport.h - frame.h) / 2);
    fitted = true;
    clamp();
  };

  const onMove = event => {
    if (!gesture) return;
    const { edge, start } = gesture;
    const dx = event.clientX - gesture.x;
    const dy = event.clientY - gesture.y;
    if (edge === 'move') {
      frame.x = start.x + dx;
      frame.y = start.y + dy;
      keepReachable();
      return;
    }
    // The opposite edge stays where it is.
    const right = start.x + start.w;
    const bottom = start.y + start.h;
    if (edge.includes('e'))
      frame.w = between(start.w + dx, minWidth, viewport.w - MARGIN - start.x);
    if (edge.includes('s'))
      frame.h = between(start.h + dy, minHeight, viewport.h - MARGIN - start.y);
    if (edge.includes('w')) {
      frame.x = Math.min(Math.max(start.x + dx, MARGIN), right - minWidth);
      frame.w = right - frame.x;
    }
    if (edge.includes('n')) {
      frame.y = Math.min(Math.max(start.y + dy, MARGIN), bottom - minHeight);
      frame.h = bottom - frame.y;
    }
  };
  const stop = () => {
    if (gesture && storageKey)
      window.localStorage.setItem(storageKey, JSON.stringify({ ...frame }));
    gesture = null;
    dragging.value = false;
    window.removeEventListener('pointermove', onMove);
    window.removeEventListener('pointerup', stop);
    window.removeEventListener('pointercancel', stop);
  };
  const startGesture = (edge, event) => {
    if (event.button !== 0 || maximized.value || isSmallScreen.value) return;
    if (edge === 'move' && event.target.closest('button, a, input')) return;
    event.preventDefault();
    touched = true;
    gesture = { edge, x: event.clientX, y: event.clientY, start: { ...frame } };
    dragging.value = true;
    window.addEventListener('pointermove', onMove);
    window.addEventListener('pointerup', stop);
    window.addEventListener('pointercancel', stop);
  };

  const onResize = () => {
    viewport.w = window.innerWidth;
    viewport.h = window.innerHeight;
    clamp();
  };
  window.addEventListener('resize', onResize);
  onBeforeUnmount(() => {
    stop();
    window.removeEventListener('resize', onResize);
  });

  const filled = computed(() => maximized.value || isSmallScreen.value);
  const zIndex = computed(() => (frontWindow.value === id ? FRONT : FRONT - 1));
  const windowStyle = computed(() =>
    filled.value
      ? { zIndex: zIndex.value }
      : {
          zIndex: zIndex.value,
          left: `${frame.x}px`,
          top: `${frame.y}px`,
          width: `${frame.w}px`,
          height: `${frame.h}px`,
        }
  );
  const toggleMaximize = () => {
    if (!isSmallScreen.value) maximized.value = !maximized.value;
  };

  return {
    bringToFront,
    dragging,
    filled,
    fitHeight,
    isSmallScreen,
    maximized,
    startGesture,
    toggleMaximize,
    windowStyle,
  };
}

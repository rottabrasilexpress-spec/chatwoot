import { computed, onBeforeUnmount, reactive, ref } from 'vue';

// A macOS-style window over the dashboard: moves by its title bar and
// resizes by any edge or corner. On small screens it fills the screen.
const MARGIN = 12;
const SMALL_SCREEN = 720;

export const RESIZE_EDGES = ['n', 's', 'e', 'w', 'ne', 'nw', 'se', 'sw'];

export function useFloatingWindow({ width, height, minWidth, minHeight }) {
  const frame = reactive({ x: 0, y: 0, w: 0, h: 0 });
  const maximized = ref(false);
  const dragging = ref(false);
  const viewport = reactive({ w: window.innerWidth, h: window.innerHeight });
  const isSmallScreen = computed(() => viewport.w < SMALL_SCREEN);
  let gesture = null;

  const between = (value, low, high) =>
    Math.min(Math.max(value, low), Math.max(low, high));
  const clamp = () => {
    frame.w = Math.min(Math.max(frame.w, minWidth), viewport.w - MARGIN * 2);
    frame.h = Math.min(Math.max(frame.h, minHeight), viewport.h - MARGIN * 2);
    frame.x = between(frame.x, MARGIN, viewport.w - frame.w - MARGIN);
    frame.y = between(frame.y, MARGIN, viewport.h - frame.h - MARGIN);
  };
  const center = () => {
    frame.w = Math.min(width, viewport.w - MARGIN * 2);
    frame.h = Math.min(height, viewport.h - MARGIN * 2);
    frame.x = Math.round((viewport.w - frame.w) / 2);
    frame.y = Math.round((viewport.h - frame.h) / 2);
    clamp();
  };
  center();

  const onMove = event => {
    if (!gesture) return;
    const { edge, start } = gesture;
    const dx = event.clientX - gesture.x;
    const dy = event.clientY - gesture.y;
    if (edge === 'move') {
      frame.x = start.x + dx;
      frame.y = start.y + dy;
      clamp();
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
  const windowStyle = computed(() =>
    filled.value
      ? undefined
      : {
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
    dragging,
    filled,
    isSmallScreen,
    maximized,
    startGesture,
    toggleMaximize,
    windowStyle,
  };
}

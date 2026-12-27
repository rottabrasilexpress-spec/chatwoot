export const isNearBottom = (element, threshold = 96) => {
  if (!element) return true;

  const distanceFromBottom =
    element.scrollHeight - element.scrollTop - element.clientHeight;

  return distanceFromBottom <= threshold;
};

export const getLiveMessageAction = ({
  newLength,
  oldLength,
  isLoadingPrevious,
  wasNearBottom,
}) => {
  if (
    !Number.isFinite(newLength) ||
    !Number.isFinite(oldLength) ||
    newLength <= oldLength ||
    isLoadingPrevious
  ) {
    return { type: 'ignore' };
  }

  if (wasNearBottom) return { type: 'scroll' };

  return {
    type: 'notify',
    addedMessages: newLength - oldLength,
  };
};

// Older messages enter above the ones on screen. Called just before they are
// drawn; the function it returns, called right after, puts what the person is
// reading back in the same spot. The spot is read at that instant, never
// before the request: the person keeps scrolling while the server answers.
export const holdReadingPlace = (panel, messages) => {
  const first = panel?.querySelector?.('[id^="message"]');
  if (!first || !messages?.some(({ id }) => first.id === `message${id}`)) {
    return () => {};
  }
  const { id } = first;
  const topOf = element => element.getBoundingClientRect().top;
  const before = topOf(first);
  return () => {
    const same = document.getElementById(id);
    if (!same) return;
    const moved = topOf(same) - before;
    // Most browsers already kept the place: touching it would stop the wheel.
    if (Math.abs(moved) >= 1) panel.scrollTop += moved;
  };
};

// The end of the conversation can change height after the scroll: a link card
// that loads, the reply box that grows with a quote. Tells when the panel or
// its last days of messages do. Returns the function that stops watching.
const WATCHED_DAYS = 3;
export const watchMessagePanelSize = (panel, onResize) => {
  if (!panel || !window.ResizeObserver) return () => {};
  const sizes = new ResizeObserver(() => onResize());
  let watched = [];
  const watchLastDays = () => {
    const last = Array.from(panel.children).slice(-WATCHED_DAYS);
    watched
      .filter(day => !last.includes(day))
      .forEach(day => {
        sizes.unobserve(day);
      });
    last
      .filter(day => !watched.includes(day))
      .forEach(day => {
        sizes.observe(day);
      });
    watched = last;
  };
  const days = new MutationObserver(watchLastDays);

  sizes.observe(panel);
  watchLastDays();
  days.observe(panel, { childList: true });
  return () => {
    sizes.disconnect();
    days.disconnect();
  };
};

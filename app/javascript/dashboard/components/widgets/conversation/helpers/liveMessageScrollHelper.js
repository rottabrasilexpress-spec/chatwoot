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

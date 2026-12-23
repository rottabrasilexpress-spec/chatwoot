// An element that can be pointed at: it has a size and is inside the window.
export const visible = element => {
  if (!element) return null;
  const { width, height, top, bottom, left, right } =
    element.getBoundingClientRect();
  if (width < 4 || height < 4) return null;
  if (bottom < 0 || right < 0) return null;
  if (top > window.innerHeight || left > window.innerWidth) return null;
  return element;
};

const PAD = 8;
const GAP = 54;
const EDGE = 16;
const clamp = (value, min, max) => Math.min(Math.max(value, min), max);

// The frame around the target, inside the window.
export const frameOf = (rect, { width, height }) => {
  if (!rect) return null;
  const top = Math.max(4, rect.top - PAD);
  const left = Math.max(4, rect.left - PAD);
  return {
    top,
    left,
    width: Math.min(width - 4, rect.right + PAD) - left,
    height: Math.min(height - 4, rect.bottom + PAD) - top,
  };
};

// Where the card goes, and the arrow between it and the target.
export const placeCard = (frame, card, view) => {
  const { width: w, height: h } = card;
  if (!frame)
    return {
      left: (view.width - w) / 2,
      top: Math.max(EDGE, (view.height - h) / 2),
    };
  const middle = {
    x: frame.left + frame.width / 2,
    y: frame.top + frame.height / 2,
  };
  const right = frame.left + frame.width;
  const bottom = frame.top + frame.height;
  if (view.width < 640) {
    const below = middle.y < view.height / 2;
    const top = below ? view.height - h - EDGE : EDGE;
    const room = below ? top - bottom : frame.top - top - h;
    return {
      left: 12,
      top,
      arrow: room > 40 && {
        x: clamp(middle.x, 24, view.width - 24),
        y: below ? bottom + 22 : frame.top - 22,
        to: below ? 'up' : 'down',
      },
    };
  }
  const y = clamp(middle.y - h / 2, EDGE, view.height - h - EDGE);
  const x = clamp(middle.x - w / 2, EDGE, view.width - w - EDGE);
  const besideY = clamp(middle.y, y + 24, y + h - 24);
  const aboveX = clamp(middle.x, x + 24, x + w - 24);
  const places = [
    {
      fits: right + GAP + w + EDGE < view.width,
      left: right + GAP,
      top: y,
      arrow: { x: right + GAP / 2, y: besideY, to: 'left' },
    },
    {
      fits: frame.left - GAP - w - EDGE > 0,
      left: frame.left - GAP - w,
      top: y,
      arrow: { x: frame.left - GAP / 2, y: besideY, to: 'right' },
    },
    {
      fits: bottom + GAP + h + EDGE < view.height,
      left: x,
      top: bottom + GAP,
      arrow: { x: aboveX, y: bottom + GAP / 2, to: 'up' },
    },
    {
      fits: frame.top - GAP - h - EDGE > 0,
      left: x,
      top: frame.top - GAP - h,
      arrow: { x: aboveX, y: frame.top - GAP / 2, to: 'down' },
    },
  ];
  // A target as big as the window keeps the card inside it.
  return (
    places.find(({ fits }) => fits) || {
      left: x,
      top: clamp(frame.top + 24, EDGE, view.height - h - EDGE),
    }
  );
};

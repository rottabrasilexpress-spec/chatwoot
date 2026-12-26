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
const GAP = 84;
const EDGE = 16;
// From here the window of the example and the card sit side by side.
export const WIDE = 940;
const clamp = (value, min, max) => Math.min(Math.max(value, min), max);

// The frame around the target, inside the window (or inside the part of it that
// scrolls, given as `bounds`).
export const frameOf = (rect, { width, height }, bounds = null) => {
  if (!rect) return null;
  const limit = bounds || { top: 0, left: 0, right: width, bottom: height };
  const top = Math.max(limit.top + 4, rect.top - PAD);
  const left = Math.max(limit.left + 4, rect.left - PAD);
  const box = {
    top,
    left,
    width: Math.min(limit.right - 4, rect.right + PAD) - left,
    height: Math.min(limit.bottom - 4, rect.bottom + PAD) - top,
  };
  return box.width > 8 && box.height > 8 ? box : null;
};

// Where the example opens: a window beside the card, the corner where the real
// notices show up, or the top of a small screen, with the card below it.
export const placeStage = (kind, card, view) => {
  if (view.width < WIDE)
    return {
      left: 8,
      top: 8,
      width: view.width - 16,
      height: Math.max(180, view.height - card.height - 72),
    };
  if (kind === 'corner') {
    const width = 384;
    return {
      left: view.width - width - EDGE,
      top: 64,
      width,
      height: view.height - 64 - EDGE,
    };
  }
  const width = Math.min(820, view.width - card.width - GAP - EDGE * 2);
  const height = Math.min(780, view.height - 48);
  return {
    left: (view.width - width - GAP - card.width) / 2,
    top: (view.height - height) / 2,
    width,
    height,
  };
};

// Where the card goes, and the arrow from it to the target.
export const placeCard = (frame, card, view, stage = null) => {
  const { width: w, height: h } = card;
  const small = view.width < (stage ? WIDE : 640);
  const beside = stage?.kind === 'window' && !small;
  if (!frame) {
    if (beside)
      return {
        left: stage.left + stage.width + GAP,
        top: clamp((view.height - h) / 2, EDGE, view.height - h - EDGE),
      };
    return {
      left: (view.width - w) / 2,
      top:
        stage && small
          ? view.height - h - EDGE
          : Math.max(EDGE, (view.height - h) / 2),
    };
  }
  const middle = {
    x: frame.left + frame.width / 2,
    y: frame.top + frame.height / 2,
  };
  const right = frame.left + frame.width;
  const bottom = frame.top + frame.height;
  if (small) {
    const below = Boolean(stage) || middle.y < view.height / 2;
    const left = (view.width - w) / 2;
    const top = below ? view.height - h - EDGE : EDGE;
    const room = below ? top - bottom : frame.top - top - h;
    const x = clamp(middle.x, 28, view.width - 28);
    const from = clamp(
      x + (x < view.width / 2 ? 56 : -56),
      40,
      view.width - 40
    );
    return {
      left,
      top,
      arrow: room > 34 && {
        to: below ? 'up' : 'down',
        tail: { x: from, y: below ? top - 4 : top + h + 4 },
        tip: { x, y: below ? bottom + 12 : frame.top - 12 },
      },
    };
  }
  const y = clamp(middle.y - h / 2, EDGE, view.height - h - EDGE);
  const x = clamp(middle.x - w / 2, EDGE, view.width - w - EDGE);
  const tailY = clamp(middle.y + 34, y + 36, y + h - 36);
  const tailX = clamp(middle.x + 44, x + 36, x + w - 36);
  const toLeft = left => ({
    to: 'left',
    tail: { x: left - 4, y: tailY },
    tip: { x: right + 14, y: middle.y },
  });
  if (beside) {
    const left = stage.left + stage.width + GAP;
    return { left, top: y, arrow: toLeft(left) };
  }
  const places = [
    {
      fits: right + GAP + w + EDGE < view.width,
      left: right + GAP,
      top: y,
      arrow: toLeft(right + GAP),
    },
    {
      fits: frame.left - GAP - w - EDGE > 0,
      left: frame.left - GAP - w,
      top: y,
      arrow: {
        to: 'right',
        tail: { x: frame.left - GAP + 4, y: tailY },
        tip: { x: frame.left - 14, y: middle.y },
      },
    },
    {
      fits: bottom + GAP + h + EDGE < view.height,
      left: x,
      top: bottom + GAP,
      arrow: {
        to: 'up',
        tail: { x: tailX, y: bottom + GAP - 4 },
        tip: { x: middle.x, y: bottom + 14 },
      },
    },
    {
      fits: frame.top - GAP - h - EDGE > 0,
      left: x,
      top: frame.top - GAP - h,
      arrow: {
        to: 'down',
        tail: { x: tailX, y: frame.top - GAP + 4 },
        tip: { x: middle.x, y: frame.top - 14 },
      },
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

// ---------- Drawing ----------
const px = value => Math.round(value * 10) / 10;

// The screen with a rounded window cut out of it, always with the same commands
// so the browser can slide it from one target to the next.
export const veilPath = (frame, { width, height }) => {
  const box = frame || {
    left: width / 2,
    top: height / 2,
    width: 0,
    height: 0,
  };
  const r = Math.min(14, box.width / 2, box.height / 2);
  const [l, t] = [px(box.left), px(box.top)];
  const [right, b] = [px(box.left + box.width), px(box.top + box.height)];
  const arc = (x, y) => `A${px(r)} ${px(r)} 0 0 1 ${px(x)} ${px(y)}`;
  return [
    `M0 0H${width}V${height}H0Z`,
    `M${px(l + r)} ${t}L${px(right - r)} ${t}${arc(right, t + r)}`,
    `L${right} ${px(b - r)}${arc(right - r, b)}`,
    `L${px(l + r)} ${b}${arc(l, b - r)}`,
    `L${l} ${px(t + r)}${arc(l + r, t)}Z`,
  ].join('');
};

// The line drawn around the target: a circle around something small, a rounded
// frame around the rest.
export const ringPath = frame => {
  const { left, top, width, height } = frame;
  if (width <= 230 && height <= 84) {
    const [rx, ry] = [width / 2 + 12, height / 2 + 9];
    const [cx, cy] = [left + width / 2, top + height / 2];
    return `M${px(cx - rx)} ${px(cy)}a${px(rx)} ${px(ry)} 0 1 1 ${px(rx * 2)} 0a${px(rx)} ${px(ry)} 0 1 1 ${px(-rx * 2)} 0`;
  }
  const r = Math.min(16, height / 2);
  const [w, h] = [px(width - r * 2), px(height - r * 2)];
  const turn = (x, y) => `a${px(r)} ${px(r)} 0 0 1 ${px(x)} ${px(y)}`;
  return `M${px(left + r)} ${px(top)}h${w}${turn(r, r)}v${h}${turn(-r, r)}h${-w}${turn(-r, -r)}v${-h}${turn(r, -r)}`;
};

// A curved arrow, from the card to the target, and its head.
export const arrowPaths = ({ tail, tip }) => {
  const [dx, dy] = [tip.x - tail.x, tip.y - tail.y];
  const length = Math.hypot(dx, dy) || 1;
  const bend = Math.min(46, length * 0.24) * (dx > 0 ? 1 : -1);
  const control = {
    x: (tail.x + tip.x) / 2 + (dy / length) * bend,
    y: (tail.y + tip.y) / 2 - (dx / length) * bend,
  };
  const angle = Math.atan2(tip.y - control.y, tip.x - control.x);
  const wing = side => {
    const at = angle + side * 2.55;
    return `${px(tip.x + Math.cos(at) * 13)} ${px(tip.y + Math.sin(at) * 13)}`;
  };
  return {
    line: `M${px(tail.x)} ${px(tail.y)}Q${px(control.x)} ${px(control.y)} ${px(tip.x)} ${px(tip.y)}`,
    head: `M${wing(1)}L${px(tip.x)} ${px(tip.y)}L${wing(-1)}`,
  };
};

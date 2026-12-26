// How the OpenRouter balance reads on screen. The server decides the level
// (Rotta::OpenRouterCredits); here it only becomes words and a battery.
export const CREDITS_URL = 'https://openrouter.ai/settings/credits';

const LONG_DAYS = 30;

const money = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'USD',
});
const wholeMoney = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'USD',
  maximumFractionDigits: 0,
});

// Intl separates "US$" from the number with a space that never breaks.
export const creditAmount = value => money.format(value);

// Never rounds up: the narrow menu must not promise more than there is.
export const shortAmount = value =>
  wholeMoney.format(Math.floor(value)).replace(/^US/, '');

// The server sends amounts only to Kelvin (Rotta::OpenRouterCredits.for_user).
export const showsMoney = credits => typeof credits?.remaining === 'number';

export const creditLevel = credits => {
  if (!credits) return 'unknown';
  return credits.percent <= 0 ? 'empty' : credits.level;
};

// 0 to 1. Something left always shows at least a sliver.
export const batteryFill = credits => {
  if (!credits || credits.percent <= 0) return 0;
  return Math.min(1, Math.max(0.08, credits.percent / 100));
};

export const lastsKey = credits => {
  if (!credits || credits.percent <= 0) return null;
  if (credits.days_left < 1) return 'LASTS_LESS';
  if (credits.days_left > LONG_DAYS) return 'LASTS_LONG';
  return Math.floor(credits.days_left) === 1 ? 'LASTS_ONE' : 'LASTS';
};

export const readingTime = (iso, now = new Date()) => {
  const at = new Date(iso);
  const time = at.toLocaleTimeString('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
  });
  if (at.toDateString() === now.toDateString()) return { time };
  const date = at.toLocaleDateString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
  });
  return { time, date };
};

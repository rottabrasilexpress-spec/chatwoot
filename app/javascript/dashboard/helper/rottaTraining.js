import { reactive } from 'vue';

// "Integração": opens by itself for who is new, comes back an hour after
// "Continuar depois", and can be seen again from the menu. Who leads opens the
// same thing as a preview, and nothing is saved.
const LATER_KEY = 'rotta_training_later';
const LATER_MS = 60 * 60 * 1000;

export const training = reactive({
  // What the server knows of this person; null for who does not have to do it.
  state: null,
  open: false,
  // do | review | preview
  mode: 'do',
});

const readLater = () => {
  try {
    return Number(window.localStorage.getItem(LATER_KEY)) || 0;
  } catch {
    return 0;
  }
};
const writeLater = value => {
  try {
    if (value) window.localStorage.setItem(LATER_KEY, String(value));
    else window.localStorage.removeItem(LATER_KEY);
  } catch {
    // Without it, the training only comes back with the next load.
  }
};

export const isPending = () => !!training.state?.pending;
export const openTraining = (mode = '') => {
  training.mode = mode || (isPending() ? 'do' : 'review');
  training.open = true;
};
const openIfDue = () => {
  if (isPending() && !training.open && Date.now() >= readLater())
    openTraining('do');
};
let clock = 0;
export const takeTraining = state => {
  training.state = state || null;
  openIfDue();
  clearInterval(clock);
  if (isPending()) clock = setInterval(openIfDue, 60000);
};
// The final questions survive a reload: the first answers, in order, and how many
// of the wrong ones were already done again.
const EXAM_KEY = 'rotta_training_exam';
export const savedExam = seed => {
  try {
    const saved = JSON.parse(window.localStorage.getItem(EXAM_KEY));
    return saved?.seed === seed && Array.isArray(saved.results) ? saved : null;
  } catch {
    return null;
  }
};
export const keepExam = value => {
  try {
    if (value) window.localStorage.setItem(EXAM_KEY, JSON.stringify(value));
    else window.localStorage.removeItem(EXAM_KEY);
  } catch {
    // Without it, a reload starts the final questions again.
  }
};

// A lead asked for it: starts from the beginning, right away.
export const trainingAsked = () => {
  writeLater(0);
  keepExam(null);
  training.open = false;
  takeTraining({ pending: true, step: null, done: [] });
};
export const closeTraining = () => {
  if (training.mode === 'do' && isPending()) writeLater(Date.now() + LATER_MS);
  training.open = false;
};
export const finishTraining = state => {
  training.state = state;
  writeLater(0);
  keepExam(null);
  clearInterval(clock);
};

// The pages of the chapters in one line, with what each one belongs to.
export const pagesOf = chapters =>
  chapters.flatMap((chapter, at) =>
    chapter.pages.map((page, index) => ({
      ...page,
      chapter,
      at,
      index,
      id: `${chapter.key}:${index}`,
      isLast: index === chapter.pages.length - 1,
    }))
  );
// Where the person stopped. A chapter that is no longer theirs goes to the first
// one not done yet.
export const pageToOpen = (pages, { step, done = [] } = {}) => {
  const saved = pages.findIndex(({ id }) => id === step);
  if (saved >= 0) return saved;
  return Math.max(
    0,
    pages.findIndex(({ chapter }) => !done.includes(chapter.key))
  );
};
export const firstName = name =>
  String(name || '')
    .trim()
    .split(/\s+/)[0] || '';
export const withName = (text, name, questions = 0) =>
  String(text || '')
    .replace(name ? '{name}' : /,? ?\{name\}/, name)
    .replace('{questions}', questions);

// An answer is [text, why] when wrong and [text, true, why] when right.
export const isRight = option => option[1] === true;
export const whyOf = option => (isRight(option) ? option[2] : option[1]);
// The same order for the same seed: going back does not shuffle again.
export const shuffled = (list, seed) => {
  const all = [...list];
  let value = seed || 1;
  for (let at = all.length - 1; at > 0; at -= 1) {
    value = (value * 48271) % 2147483647;
    const to = value % (at + 1);
    [all[at], all[to]] = [all[to], all[at]];
  }
  return all;
};

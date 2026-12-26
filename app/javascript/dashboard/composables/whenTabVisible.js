// Runs a screen refresh now or, with the tab hidden, once when it is shown
// again. Many hidden tabs would otherwise all ask the server for numbers
// nobody is looking at. The last task of each key wins.
const waiting = new Map();

const flush = () => {
  if (document.hidden) return;
  document.removeEventListener('visibilitychange', flush);
  const tasks = [...waiting.values()];
  waiting.clear();
  tasks.forEach(task => task());
};

export const whenTabVisible = (key, task) => {
  if (!document.hidden) {
    task();
    return;
  }
  if (!waiting.size) document.addEventListener('visibilitychange', flush);
  waiting.set(key, task);
};

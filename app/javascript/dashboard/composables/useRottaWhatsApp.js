import { onBeforeUnmount, onMounted, ref } from 'vue';

// Talks to the "Rotta Controller WhatsApp" extension through window
// messages. Nothing loads until a card that needs it is on screen.
const FROM_PAGE = 'rotta-chat';
const FROM_EXT = 'rotta-wa-ext';

export const extensionVersion = () =>
  document.documentElement.dataset.rottaWa || '';

export const useRottaWhatsApp = () => {
  const version = ref(extensionVersion());
  const jobs = ref({});
  const listeners = new Map();

  const onMessage = event => {
    if (event.source !== window || event.origin !== window.location.origin) {
      return;
    }
    const data = event.data;
    if (!data || data.source !== FROM_EXT) return;
    if (data.type === 'rotta-wa:ready') {
      version.value = String(data.version || extensionVersion());
      return;
    }
    if (data.type === 'rotta-wa:status' && data.id && jobs.value[data.id]) {
      const { source, type, ...rest } = data;
      jobs.value = {
        ...jobs.value,
        [data.id]: { ...jobs.value[data.id], ...rest },
      };
      listeners.get(data.id)?.(jobs.value[data.id]);
    }
  };

  const ping = () =>
    window.postMessage(
      { source: FROM_PAGE, type: 'rotta-wa:ping' },
      window.location.origin
    );

  // Starts a group request; onUpdate gets each step until done or error.
  const createGroup = (job, onUpdate) => {
    const id = `g${Date.now().toString(36)}${Math.random().toString(36).slice(2, 7)}`;
    jobs.value = { ...jobs.value, [id]: { id, status: 'sent' } };
    if (onUpdate) listeners.set(id, onUpdate);
    window.postMessage(
      { source: FROM_PAGE, type: 'rotta-wa:create', id, job },
      window.location.origin
    );
    return id;
  };

  onMounted(() => {
    window.addEventListener('message', onMessage);
    ping();
  });
  onBeforeUnmount(() => {
    window.removeEventListener('message', onMessage);
    listeners.clear();
  });

  return { version, jobs, ping, createGroup };
};

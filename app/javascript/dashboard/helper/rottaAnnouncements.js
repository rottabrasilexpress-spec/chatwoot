import { computed, reactive } from 'vue';
import RottaAnnouncementsAPI from 'dashboard/api/rottaAnnouncements';

// What the master or the manager told this person and waits for a reading.
export const KINDS = {
  notice: { name: 'Aviso', icon: 'i-lucide-megaphone' },
  important: { name: 'Importante', icon: 'i-lucide-triangle-alert' },
  praise: { name: 'Parabéns', icon: 'i-lucide-party-popper' },
};
export const kindOf = key => KINDS[key] || KINDS.notice;
export const LIMITS = { title: 80, body: 1500 };

// "Ler depois" brings it back after this time, or when the chat is opened.
const LATER = 60 * 60 * 1000;
export const inbox = reactive({ list: [], later: [] });
export const nextAnnouncement = computed(() =>
  inbox.list.find(({ id }) => !inbox.later.includes(id))
);

export const loadAnnouncements = async () => {
  try {
    const { data } = await RottaAnnouncementsAPI.pending();
    inbox.list = data.announcements || [];
  } catch {
    // It comes with the next opening of the chat.
  }
};
export const readLater = id => {
  inbox.later.push(id);
  setTimeout(() => {
    inbox.later = inbox.later.filter(item => item !== id);
  }, LATER);
};
export const confirmReading = async id => {
  await RottaAnnouncementsAPI.read(id);
  inbox.list = inbox.list.filter(item => item.id !== id);
};

const clock = value =>
  new Intl.DateTimeFormat('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
    timeZone: 'America/Sao_Paulo',
  }).format(value);
const day = value =>
  new Intl.DateTimeFormat('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    timeZone: 'America/Sao_Paulo',
  }).format(value);
export const when = (value, now = new Date()) => {
  const date = new Date(value);
  return `${day(date) === day(now) ? 'Hoje' : day(date)}, ${clock(date)}`;
};

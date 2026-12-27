import { reactive } from 'vue';
import NotificationSubscriptions from 'dashboard/api/notificationSubscription';
import { noticeOwner, saveNoticeOwner } from './deviceNotices';
import { getPushSubscriptionPayload } from './pushHelper';

// The chat installed as an app on the phone or the computer: which device this
// is, the installation Chrome offers, the notices and the window about it all.
export const phoneApp = reactive({
  open: false,
  canPrompt: Boolean(window.rottaInstallPrompt),
  installed: false,
  // unsupported | off | denied | on
  notices: 'off',
});

export const openPhoneApp = () => {
  phoneApp.open = true;
};
export const closePhoneApp = () => {
  phoneApp.open = false;
};

// An iPad says it is a Mac; the touch screen gives it away.
export const deviceOf = ({ userAgent = '', maxTouchPoints = 0 } = {}) => {
  if (/iPhone|iPod|iPad/.test(userAgent)) return 'iphone';
  if (/Macintosh/.test(userAgent) && maxTouchPoints > 1) return 'iphone';
  return /Android/.test(userAgent) ? 'android' : 'computer';
};
// Links opened inside WhatsApp, Instagram or Facebook cannot install anything.
export const isInsideAnotherApp = (userAgent = '') =>
  /FBAN|FBAV|Instagram|WhatsApp|; wv\)/.test(userAgent) ||
  (/iPhone|iPad/.test(userAgent) && !/Safari/.test(userAgent));

export const isInstalled = () =>
  window.navigator.standalone === true ||
  Boolean(window.matchMedia?.('(display-mode: standalone)').matches);

export const install = async () => {
  const prompt = window.rottaInstallPrompt;
  if (!prompt) return false;
  // Chrome lets each offer be used only once.
  window.rottaInstallPrompt = null;
  phoneApp.canPrompt = false;
  await prompt.prompt();
  const { outcome } = await prompt.userChoice;
  if (outcome === 'accepted') phoneApp.installed = true;
  return outcome === 'accepted';
};

const canNotify = () =>
  'serviceWorker' in navigator &&
  'PushManager' in window &&
  'Notification' in window &&
  Boolean(window.chatwootConfig?.vapidPublicKey);

const currentSubscription = async () => {
  const registration = await navigator.serviceWorker.register('/sw.js');
  return registration.pushManager.getSubscription();
};

export const readNotices = async () => {
  if (!canNotify()) phoneApp.notices = 'unsupported';
  else if (Notification.permission === 'denied') phoneApp.notices = 'denied';
  else {
    const subscription = await currentSubscription().catch(() => null);
    phoneApp.notices =
      subscription && Notification.permission === 'granted' ? 'on' : 'off';
  }
  return phoneApp.notices;
};

const subscribe = async () => {
  await navigator.serviceWorker.register('/sw.js');
  const { pushManager } = await navigator.serviceWorker.ready;
  const options = {
    userVisibleOnly: true,
    applicationServerKey: window.chatwootConfig.vapidPublicKey,
  };
  try {
    return await pushManager.subscribe(options);
  } catch (error) {
    // Left from another key: that one no longer receives anything.
    const old = await pushManager.getSubscription();
    if (!old) throw error;
    await old.unsubscribe();
    return pushManager.subscribe(options);
  }
};

// It must start from a tap: iPhone refuses the question otherwise.
export const turnOnNotices = async userId => {
  if (!canNotify()) return readNotices();
  const permission = await Notification.requestPermission();
  if (permission === 'granted') {
    const subscription = await subscribe();
    await NotificationSubscriptions.create(
      getPushSubscriptionPayload(subscription)
    );
    saveNoticeOwner(userId);
  }
  return readNotices();
};

// Every time the chat opens. Whoever had the notices on keeps them, also after
// signing out and in again; somebody else on the same device never gets them.
export const keepNotices = async userId => {
  if (!userId || !canNotify() || Notification.permission !== 'granted')
    return false;
  const owner = noticeOwner();
  const current = await currentSubscription();
  const isOwner = owner === String(userId);
  if (current && owner && !isOwner) {
    await current.unsubscribe();
    return false;
  }
  if (!current && !isOwner) return false;
  await NotificationSubscriptions.create(
    getPushSubscriptionPayload(current || (await subscribe()))
  );
  saveNoticeOwner(userId);
  await readNotices();
  return true;
};

export const turnOffNotices = async () => {
  const subscription = await currentSubscription();
  await subscription?.unsubscribe();
  saveNoticeOwner(null);
  return readNotices();
};

export const noticeAddress = async () =>
  (await currentSubscription())?.endpoint;

const clearBadge = () => {
  if (document.visibilityState === 'visible')
    navigator.clearAppBadge?.().catch(() => {});
};

// The bar with the clock follows the colours of the chat.
const paintStatusBar = () => {
  const root = document.querySelector('.rotta-app-root');
  const meta = document.querySelector('meta[name="theme-color"]');
  if (!root || !meta) return;
  const color = window.getComputedStyle(root).backgroundColor;
  if (color && meta.content !== color) meta.content = color;
};

export const startPhoneApp = router => {
  window.addEventListener('rotta-install-ready', () => {
    phoneApp.canPrompt = true;
  });
  window.addEventListener('appinstalled', () => {
    phoneApp.installed = true;
    phoneApp.canPrompt = false;
  });
  // A tap on a notice, with the app already open.
  navigator.serviceWorker?.addEventListener('message', ({ data }) => {
    if (data?.type === 'rotta-open' && data.path?.startsWith('/app'))
      router.push(data.path);
  });
  document.addEventListener('visibilitychange', clearBadge);
  clearBadge();

  const observer = new MutationObserver(() =>
    window.requestAnimationFrame(paintStatusBar)
  );
  [document.documentElement, document.body].forEach(element =>
    observer.observe(element, {
      attributes: true,
      attributeFilter: ['class', 'data-rotta-theme'],
    })
  );
  paintStatusBar();
};

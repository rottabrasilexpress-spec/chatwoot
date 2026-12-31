/* eslint-disable no-restricted-globals */
/* globals clients */
// The notices of the chat installed as an app. There is no cache here on
// purpose: every update of the chat has to reach everybody at once.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => event.waitUntil(clients.claim()));

// Always on the address the app was opened at, whatever host the server wrote.
const localUrl = url => {
  try {
    const { pathname, search } = new URL(url || '/', self.location.origin);
    return new URL(pathname + search, self.location.origin).href;
  } catch (error) {
    return `${self.location.origin}/`;
  }
};
const pathOf = url => new URL(url).pathname.replace(/\/$/, '');
// The same conversation has other addresses, inside a label for example.
const conversationOf = url =>
  (pathOf(url).match(/\/conversations\/(\d+)/) || [])[1];
const windows = () =>
  clients.matchAll({ type: 'window', includeUncontrolled: true });
// Safari cancels the permission of who receives a push and shows nothing.
const isApple = /iPhone|iPad|Macintosh/.test(self.navigator.userAgent);

const notify = async data => {
  const url = localUrl(data.url);
  if (!isApple) {
    const open = await windows();
    const isReading = open.some(
      client =>
        client.focused &&
        conversationOf(url) &&
        conversationOf(client.url) === conversationOf(url)
    );
    if (isReading) return;
  }
  await self.registration.showNotification(data.title || 'RottaChat', {
    body: data.body || '',
    tag: data.tag,
    renotify: Boolean(data.tag),
    icon: '/brand-assets/app/icon-192.png?v=2',
    badge: '/brand-assets/app/badge-96.png',
    lang: 'pt-BR',
    data: { url },
  });
  if (self.navigator.setAppBadge) {
    await self.navigator.setAppBadge().catch(() => {});
  }
};

self.addEventListener('push', event => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (error) {
    data = {};
  }
  event.waitUntil(notify(data));
});

// Uses the window that is already open: the app goes to the conversation
// without loading again (helper/phoneApp.js listens to it).
const openConversation = async url => {
  const open = await windows();
  const client =
    open.find(item => item.focused) ||
    open.find(item => pathOf(item.url).startsWith('/app'));
  if (!client) {
    await clients.openWindow(url);
    return;
  }
  await client.focus();
  client.postMessage({ type: 'rotta-open', path: new URL(url).pathname });
};

self.addEventListener('notificationclick', event => {
  event.notification.close();
  event.waitUntil(openConversation(localUrl(event.notification.data?.url)));
});

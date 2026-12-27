// Who turned the notices on in this device. Clients' messages arrive on the
// locked screen, so they belong to that person and stop when they sign out.
const OWNER_KEY = 'rotta_notices_owner';

export const noticeOwner = () => {
  try {
    return window.localStorage.getItem(OWNER_KEY) || '';
  } catch {
    return '';
  }
};
export const saveNoticeOwner = userId => {
  try {
    if (userId) window.localStorage.setItem(OWNER_KEY, String(userId));
    else window.localStorage.removeItem(OWNER_KEY);
  } catch {
    // Without it, the person turns the notices on again after signing in.
  }
};

// On the sign-in page, with nobody signed in. The owner is kept: if the same
// person comes back, the notices come back too. The server drops the address by
// itself at the next notice.
export const silenceDevice = async () => {
  if (!('serviceWorker' in navigator)) return false;
  const registration = await navigator.serviceWorker.getRegistration('/');
  const subscription = await registration?.pushManager?.getSubscription();
  return subscription ? subscription.unsubscribe() : false;
};

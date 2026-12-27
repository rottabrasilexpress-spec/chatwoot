import NotificationSubscriptions from 'dashboard/api/notificationSubscription';
import { noticeOwner, saveNoticeOwner, silenceDevice } from '../deviceNotices';
import { keepNotices, turnOffNotices, turnOnNotices } from '../phoneApp';

vi.mock('dashboard/api/notificationSubscription', () => ({
  default: { create: vi.fn(() => Promise.resolve()) },
}));

let current;
const device = () => {
  const subscription = {
    endpoint: 'https://push.example/1',
    getKey: () => new Uint8Array([1]),
    unsubscribe: vi.fn(async () => {
      current = null;
      return true;
    }),
  };
  return subscription;
};

describe('notices of this device', () => {
  beforeEach(() => {
    current = null;
    window.localStorage.clear();
    NotificationSubscriptions.create.mockClear();
    const registration = {
      pushManager: {
        getSubscription: async () => current,
        subscribe: async () => {
          current = device();
          return current;
        },
      },
    };
    vi.stubGlobal('PushManager', class {});
    vi.stubGlobal('Notification', {
      permission: 'granted',
      requestPermission: async () => 'granted',
    });
    window.chatwootConfig = { vapidPublicKey: 'key' };
    Object.defineProperty(navigator, 'serviceWorker', {
      configurable: true,
      value: {
        ready: Promise.resolve(registration),
        register: async () => registration,
        getRegistration: async () => registration,
      },
    });
  });
  afterEach(() => vi.unstubAllGlobals());

  it('stops on the sign-in page and comes back for the same person', async () => {
    await turnOnNotices(2);
    expect(await silenceDevice()).toBe(true);
    expect(current).toBe(null);
    expect(await keepNotices(2)).toBe(true);
    expect(current).not.toBe(null);
    expect(NotificationSubscriptions.create).toHaveBeenCalledTimes(2);
  });

  it('never passes to another person who signs in', async () => {
    await turnOnNotices(2);
    await silenceDevice();
    expect(await keepNotices(3)).toBe(false);
    expect(current).toBe(null);
  });

  it('is cancelled when another person is signed in already', async () => {
    await turnOnNotices(2);
    expect(await keepNotices(3)).toBe(false);
    expect(current).toBe(null);
    expect(NotificationSubscriptions.create).toHaveBeenCalledTimes(1);
  });

  it('keeps who had turned it on before this rule', async () => {
    current = device();
    expect(await keepNotices(2)).toBe(true);
    expect(noticeOwner()).toBe('2');
  });

  it('does not come back after being turned off', async () => {
    await turnOnNotices(2);
    await turnOffNotices();
    expect(await keepNotices(2)).toBe(false);
    expect(current).toBe(null);
  });

  it('asks nothing of who never turned it on', async () => {
    expect(await silenceDevice()).toBe(false);
    expect(await keepNotices(2)).toBe(false);
    saveNoticeOwner(2);
    Notification.permission = 'denied';
    expect(await keepNotices(2)).toBe(false);
    expect(NotificationSubscriptions.create).not.toHaveBeenCalled();
  });
});

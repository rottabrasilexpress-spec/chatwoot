import { effectScope, nextTick, ref } from 'vue';
import { flushPromises } from '@vue/test-utils';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useDriverPhoto } from '../useDriverPhoto';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { driverPhoto: vi.fn() },
}));

const image = name => new Blob([name], { type: 'image/jpeg' });

describe('useDriverPhoto', () => {
  let scope;
  const start = phone => {
    scope = effectScope();
    return scope.run(() => useDriverPhoto(phone));
  };
  beforeEach(() => {
    vi.clearAllMocks();
    let n = 0;
    URL.createObjectURL = vi.fn(() => {
      n += 1;
      return `blob:${n}`;
    });
    URL.revokeObjectURL = vi.fn();
  });
  afterEach(() => scope.stop());

  it('shows the photo WhatsApp gives', async () => {
    RottaHubAPI.driverPhoto.mockResolvedValue({ data: image('a') });
    const url = start(ref('(51) 9951-1411'));
    await flushPromises();
    expect(RottaHubAPI.driverPhoto).toHaveBeenCalledWith('5199511411');
    expect(url.value).toBe('blob:1');
  });

  it('keeps the initials when there is no photo or no answer', async () => {
    RottaHubAPI.driverPhoto.mockResolvedValueOnce({ data: new Blob([]) });
    const phone = ref('51999511411');
    const url = start(phone);
    await flushPromises();
    expect(url.value).toBe('');
    RottaHubAPI.driverPhoto.mockRejectedValueOnce(new Error('offline'));
    phone.value = '11999990000';
    await flushPromises();
    expect(url.value).toBe('');
  });

  it('never shows the photo of the previous driver', async () => {
    let answerFirst;
    RottaHubAPI.driverPhoto
      .mockReturnValueOnce(
        new Promise(resolve => {
          answerFirst = resolve;
        })
      )
      .mockResolvedValueOnce({ data: new Blob([]) });
    const phone = ref('51999511411');
    const url = start(phone);
    phone.value = '11999990000';
    await nextTick();
    answerFirst({ data: image('primeiro') });
    await flushPromises();
    expect(url.value).toBe('');
  });

  it('asks nothing without a phone', async () => {
    start(ref(''));
    await flushPromises();
    expect(RottaHubAPI.driverPhoto).not.toHaveBeenCalled();
  });
});

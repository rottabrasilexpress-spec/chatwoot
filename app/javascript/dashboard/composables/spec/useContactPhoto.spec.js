import { ref, nextTick } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useContactPhoto } from '../useContactPhoto';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { contactPhoto: vi.fn() },
}));
vi.mock('vue', async importOriginal => ({
  ...(await importOriginal()),
  onBeforeUnmount: vi.fn(),
}));

describe('useContactPhoto', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    global.URL.createObjectURL = vi.fn(() => 'blob:full-photo');
    global.URL.revokeObjectURL = vi.fn();
  });

  it('turns the full photo into a URL once, on demand', async () => {
    RottaHubAPI.contactPhoto.mockResolvedValue({
      status: 200,
      data: new Blob(['x'], { type: 'image/jpeg' }),
    });
    const contact = ref({ id: 7 });
    const { fullUrl, load } = useContactPhoto(contact);
    expect(RottaHubAPI.contactPhoto).not.toHaveBeenCalled();
    await load();
    await load();
    expect(RottaHubAPI.contactPhoto).toHaveBeenCalledTimes(1);
    expect(RottaHubAPI.contactPhoto).toHaveBeenCalledWith(7);
    expect(fullUrl.value).toBe('blob:full-photo');
  });

  it('keeps the preview when WhatsApp has no photo', async () => {
    RottaHubAPI.contactPhoto.mockResolvedValue({
      status: 204,
      data: new Blob([]),
    });
    const { fullUrl, load } = useContactPhoto(ref({ id: 8 }));
    await load();
    expect(fullUrl.value).toBe('');
  });

  it('forgets the photo when the conversation changes contact', async () => {
    RottaHubAPI.contactPhoto.mockResolvedValue({
      status: 200,
      data: new Blob(['x'], { type: 'image/png' }),
    });
    const contact = ref({ id: 1 });
    const { fullUrl, load } = useContactPhoto(contact);
    await load();
    contact.value = { id: 2 };
    await nextTick();
    expect(fullUrl.value).toBe('');
    expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:full-photo');
  });

  it('tries again later after a failed request', async () => {
    RottaHubAPI.contactPhoto.mockRejectedValueOnce(new Error('offline'));
    RottaHubAPI.contactPhoto.mockResolvedValueOnce({
      status: 200,
      data: new Blob(['x'], { type: 'image/jpeg' }),
    });
    const { fullUrl, load } = useContactPhoto(ref({ id: 3 }));
    await load();
    expect(fullUrl.value).toBe('');
    await load();
    expect(fullUrl.value).toBe('blob:full-photo');
  });
});

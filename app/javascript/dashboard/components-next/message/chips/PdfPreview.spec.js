import { flushPromises, mount } from '@vue/test-utils';
import PdfPreview from './PdfPreview.vue';

const deferred = () => {
  let resolve;
  const promise = new Promise(done => {
    resolve = done;
  });
  return { promise, resolve };
};

const pdfResponse = body => ({
  ok: true,
  blob: () => Promise.resolve(new Blob([body], { type: 'application/pdf' })),
});

describe('PdfPreview', () => {
  let created;
  let revoked;

  beforeEach(() => {
    created = [];
    revoked = [];
    let next = 0;
    vi.stubGlobal('URL', {
      ...URL,
      createObjectURL: () => {
        next += 1;
        const url = `blob:pdf-${next}`;
        created.push(url);
        return url;
      },
      revokeObjectURL: url => revoked.push(url),
    });
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    document.body.innerHTML = '';
  });

  it('ignores a stale load after close and reopen, and leaks no URL', async () => {
    const first = deferred();
    const second = deferred();
    const signals = [];
    const fetchMock = vi
      .fn()
      .mockImplementationOnce((_url, options) => {
        signals.push(options.signal);
        return first.promise;
      })
      .mockImplementationOnce((_url, options) => {
        signals.push(options.signal);
        return second.promise;
      });
    vi.stubGlobal('fetch', fetchMock);

    const wrapper = mount(PdfPreview, {
      props: { url: '/file.pdf', fileName: 'file.pdf', open: true },
      global: { mocks: { $t: key => key }, stubs: { Icon: true } },
      attachTo: document.body,
    });
    await wrapper.setProps({ open: false });
    await wrapper.setProps({ open: true });

    expect(signals[0].aborted).toBe(true);

    second.resolve(pdfResponse('%PDF second'));
    await flushPromises();
    first.resolve(pdfResponse('%PDF first'));
    await flushPromises();

    expect(created).toEqual(['blob:pdf-1']);
    expect(document.querySelector('iframe')?.getAttribute('src')).toBe(
      'blob:pdf-1'
    );

    wrapper.unmount();
    expect(revoked).toContain('blob:pdf-1');
  });
});

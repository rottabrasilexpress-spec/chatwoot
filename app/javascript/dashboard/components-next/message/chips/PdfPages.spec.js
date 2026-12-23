import { flushPromises, mount } from '@vue/test-utils';
import { drawsPdfInPage } from 'dashboard/helper/pdfViewer';
import PdfPages from './PdfPages.vue';

const pdfFile = () => {
  const blob = new Blob(['%PDF'], { type: 'application/pdf' });
  blob.arrayBuffer = () => Promise.resolve(new ArrayBuffer(4));
  return blob;
};

const reader = ({ numPages, fails = false }) => {
  const render = vi.fn(() => ({ promise: Promise.resolve() }));
  const destroy = vi.fn();
  window.pdfjsLib = {
    getDocument: () => ({
      promise: fails
        ? Promise.reject(new Error('broken'))
        : Promise.resolve({
            numPages,
            destroy,
            getPage: async () => ({
              getViewport: ({ scale }) => ({
                width: 600 * scale,
                height: 800 * scale,
              }),
              render,
            }),
          }),
    }),
  };
  return { render, destroy };
};

const open = async () => {
  const wrapper = mount(PdfPages, {
    props: { blob: pdfFile() },
    global: { stubs: { Icon: true } },
  });
  await flushPromises();
  return wrapper;
};

describe('PdfPages', () => {
  beforeEach(() => {
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({});
  });

  afterEach(() => {
    vi.restoreAllMocks();
    delete window.pdfjsLib;
  });

  it('draws every page and lets the file go when it closes', async () => {
    const { render, destroy } = reader({ numPages: 3 });
    const wrapper = await open();
    expect(wrapper.findAll('canvas')).toHaveLength(3);
    expect(render).toHaveBeenCalledTimes(3);
    wrapper.unmount();
    expect(destroy).toHaveBeenCalledOnce();
  });

  it('stops at 30 pages and says so', async () => {
    const { render } = reader({ numPages: 80 });
    const wrapper = await open();
    expect(render).toHaveBeenCalledTimes(30);
    expect(wrapper.text()).toContain('MORE_PAGES');
  });

  it('explains a file that cannot be drawn', async () => {
    reader({ fails: true });
    const wrapper = await open();
    expect(wrapper.find('canvas').exists()).toBe(false);
    expect(wrapper.text()).not.toBe('');
  });
});

describe('drawsPdfInPage', () => {
  const on = device => {
    vi.stubGlobal('navigator', device);
    const result = drawsPdfInPage();
    vi.unstubAllGlobals();
    return result;
  };

  it('trusts the browser on a computer and not on phones and tablets', () => {
    const windows = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/143';
    const mac = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Safari/605';
    const iphone = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)';
    const android = 'Mozilla/5.0 (Linux; Android 15) Chrome/143 Mobile';
    expect(on({ userAgent: windows, pdfViewerEnabled: true })).toBe(true);
    expect(on({ userAgent: mac, maxTouchPoints: 0 })).toBe(true);
    expect(on({ userAgent: mac, maxTouchPoints: 5 })).toBe(false);
    expect(on({ userAgent: iphone, pdfViewerEnabled: true })).toBe(false);
    expect(on({ userAgent: android, pdfViewerEnabled: false })).toBe(false);
  });
});

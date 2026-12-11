import { flushPromises, mount } from '@vue/test-utils';
import MakeContractDialog from './MakeContractDialog.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { reserveHubWindow } from 'dashboard/helper/rottaHubTrail';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { createContractDraft: vi.fn() },
}));
vi.mock('dashboard/helper/rottaHubTrail', () => ({
  reserveHubWindow: vi.fn(),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const DialogStub = {
  name: 'Dialog',
  emits: ['confirm', 'close'],
  props: ['title', 'description', 'width'],
  methods: {
    open: vi.fn(),
    close() {
      this.$emit('close');
    },
  },
  template:
    '<form @submit.prevent="$emit(\'confirm\')"><slot /><slot name="footer" /></form>',
};

const mountDialog = () =>
  mount(MakeContractDialog, {
    props: {
      conversationId: 6556,
      messageId: 91,
      attachments: [
        {
          id: 1,
          fileType: 'image',
          extension: 'jpg',
          fileSize: 2048,
          dataUrl: 'https://x/cnh.jpg',
        },
      ],
    },
    global: { stubs: { Dialog: DialogStub } },
  });

describe('MakeContractDialog', () => {
  let hubWindow;
  beforeEach(() => {
    vi.clearAllMocks();
    hubWindow = { go: vi.fn(), release: vi.fn() };
    reserveHubWindow.mockReturnValue(hubWindow);
  });

  it('mostra o documento e o que será preenchido', () => {
    const wrapper = mountDialog();
    expect(wrapper.text()).toContain('cnh.jpg');
    expect(wrapper.text()).toContain('2 KB');
    expect(wrapper.text()).toContain('ROTTA_HUB.CONTRACT.FILL_VALUE');
  });

  it('abre o hub no rascunho criado', async () => {
    RottaHubAPI.createContractDraft.mockResolvedValue({
      data: { url: 'https://hub/?draft=abc' },
    });
    const wrapper = mountDialog();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(RottaHubAPI.createContractDraft).toHaveBeenCalledWith(6556, 91);
    expect(hubWindow.go).toHaveBeenCalledWith('https://hub/?draft=abc');
    expect(wrapper.emitted('close')).toBeTruthy();
  });

  it('libera a aba e avisa quando o hub falha', async () => {
    RottaHubAPI.createContractDraft.mockRejectedValue({
      response: { data: { error: 'Hub indisponível.' } },
    });
    const wrapper = mountDialog();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(hubWindow.release).toHaveBeenCalled();
    expect(hubWindow.go).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith('Hub indisponível.');
  });

  it('não envia duas vezes com clique duplo', async () => {
    let resolve;
    RottaHubAPI.createContractDraft.mockReturnValue(
      new Promise(r => {
        resolve = r;
      })
    );
    const wrapper = mountDialog();
    await wrapper.find('form').trigger('submit');
    await wrapper.find('form').trigger('submit');
    expect(RottaHubAPI.createContractDraft).toHaveBeenCalledTimes(1);
    resolve({ data: { url: 'u' } });
    await flushPromises();
  });
});

import { flushPromises, mount } from '@vue/test-utils';
import MakeContractDialog from './MakeContractDialog.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { reserveHubWindow } from 'dashboard/helper/rottaHubTrail';
import { useAlert } from 'dashboard/composables';
import { labelToasts } from 'dashboard/helper/rottaLabelToast';

vi.mock('dashboard/api/rottaHub', () => ({
  default: {
    createContractDraft: vi.fn(),
    contractPreview: vi.fn(),
    contractCheck: vi.fn(),
  },
}));
vi.mock('dashboard/helper/rottaHubTrail', () => ({
  reserveHubWindow: vi.fn(),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStoreGetters: () => ({ 'labels/getLabels': { value: [] } }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const FIELDS = [
  {
    key: 'origin_address',
    status: 'ok',
    value: 'Avenida Blumenau, 891, Rota do Sol, Sorriso/MT',
    note: 'client',
  },
  {
    key: 'freight_value',
    status: 'check',
    value: 'R$ 5.100,00',
    note: 'audit',
    reason: 'Há duas opções sem escolha do cliente.',
  },
  { key: 'delivery_date', status: 'missing', value: null, note: 'none' },
];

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
    RottaHubAPI.contractPreview.mockResolvedValue({ data: { job_id: 'j1' } });
    RottaHubAPI.contractCheck.mockResolvedValue({
      data: { status: 'done', result: { fields: FIELDS } },
    });
  });

  it('mostra o documento e a conferência com as cores', async () => {
    const wrapper = mountDialog();
    expect(wrapper.text()).toContain('cnh.jpg');
    expect(wrapper.text()).toContain('2 KB');
    expect(wrapper.text()).toContain('ROTTA_HUB.CONTRACT.CHECK_READING');
    await flushPromises();
    expect(RottaHubAPI.contractPreview).toHaveBeenCalledWith(6556, 91);
    expect(wrapper.text()).toContain('Avenida Blumenau, 891');
    expect(wrapper.find('.make-contract__row.is-ok').exists()).toBe(true);
    expect(wrapper.find('.make-contract__row.is-check').exists()).toBe(true);
    expect(wrapper.find('.make-contract__row.is-missing').exists()).toBe(true);
    expect(wrapper.text()).toContain('ROTTA_HUB.CONTRACT.AI_SAYS');
  });

  it('espera a conferência antes de abrir, a não ser que peça para não esperar', async () => {
    RottaHubAPI.contractCheck.mockResolvedValue({
      data: { status: 'reading' },
    });
    RottaHubAPI.createContractDraft.mockResolvedValue({ data: { url: 'u' } });
    const wrapper = mountDialog();
    await flushPromises();
    await wrapper.find('form').trigger('submit');
    expect(RottaHubAPI.createContractDraft).not.toHaveBeenCalled();
    await wrapper.find('.make-contract__skip').trigger('click');
    await flushPromises();
    expect(RottaHubAPI.createContractDraft).toHaveBeenCalledTimes(1);
  });

  it('abre o hub no rascunho criado', async () => {
    RottaHubAPI.createContractDraft.mockResolvedValue({
      data: { url: 'https://hub/?draft=abc' },
    });
    const wrapper = mountDialog();
    await flushPromises();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(RottaHubAPI.createContractDraft).toHaveBeenCalledWith(6556, 91);
    expect(hubWindow.go).toHaveBeenCalledWith('https://hub/?draft=abc');
    expect(wrapper.emitted('close')).toBeTruthy();
  });

  it('mostra as etiquetas trocadas pelo contrato', async () => {
    RottaHubAPI.createContractDraft.mockResolvedValue({
      data: {
        url: 'u',
        labels: {
          status: 'applied',
          contact_name: 'Marina',
          reason: 'draft',
          added: ['clientes-fechados'],
          removed: ['orcamento-feito'],
          kept: ['caio-atencao'],
        },
      },
    });
    const wrapper = mountDialog();
    await flushPromises();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(labelToasts.items[0]).toMatchObject({
      action: 'swap',
      contactName: 'Marina',
      removed: [{ title: 'Orçamento feito ✅' }],
      kept: [{ title: 'Caio Atenção' }],
    });
    expect(useAlert).not.toHaveBeenCalled();
  });

  it('explica quando a etiqueta espera o envio por falta de data', async () => {
    labelToasts.items.splice(0);
    RottaHubAPI.createContractDraft.mockResolvedValue({
      data: {
        url: 'u',
        labels: { status: 'sem_data', added: [], removed: [] },
      },
    });
    const wrapper = mountDialog();
    await flushPromises();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith('ROTTA_HUB.CONTRACT.LABEL_WAITS');
    expect(labelToasts.items).toHaveLength(0);
  });

  it('libera a aba e avisa quando o hub falha', async () => {
    RottaHubAPI.createContractDraft.mockRejectedValue({
      response: { data: { error: 'Hub indisponível.' } },
    });
    const wrapper = mountDialog();
    await flushPromises();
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
    await flushPromises();
    await wrapper.find('form').trigger('submit');
    await wrapper.find('form').trigger('submit');
    expect(RottaHubAPI.createContractDraft).toHaveBeenCalledTimes(1);
    resolve({ data: { url: 'u' } });
    await flushPromises();
  });
});

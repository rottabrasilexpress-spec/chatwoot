import { flushPromises, mount } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import OutsideSignature from './OutsideSignature.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useAlert } from 'dashboard/composables';

const dispatch = vi.fn();
vi.mock('vuex', () => ({ useStore: () => ({ dispatch }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/rottaHub', () => ({
  default: { outsidePapers: vi.fn(), outsideSignature: vi.fn() },
}));

const papers = [
  { message_id: 4, name: 'lista.pdf', sent_at: '2026-12-31T12:00:00Z' },
  {
    message_id: 5,
    name: 'contrato.pdf',
    sent_at: '2026-12-31T13:00:00Z',
    signature: 'gov',
  },
];
const build = doc =>
  mount(OutsideSignature, {
    props: { contact: { id: 7 }, doc: { envelope_id: 'e', ...doc } },
  });
const press = async (wrapper, text) => {
  await wrapper
    .findAll('button')
    .find(button => button.text().includes(text))
    .trigger('click');
  await flushPromises();
};

describe('OutsideSignature', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    RottaHubAPI.outsidePapers.mockResolvedValue({ data: { papers } });
    RottaHubAPI.outsideSignature.mockResolvedValue({
      data: { contact: { id: 7 } },
    });
  });

  it('is offered only while the contract waits for the client', () => {
    const offered = state => build({ state }).find('.outs__open').exists();
    expect(['sent', 'viewed', 'expired', 'refused'].map(offered)).toEqual(
      Array(4).fill(true)
    );
    expect(
      ['missing', 'sending', 'signed', 'canceled', 'archived'].map(offered)
    ).toEqual(Array(5).fill(false));
  });

  it('picks the signed PDF and asks before saving', async () => {
    const wrapper = build({ state: 'sent' });
    await press(wrapper, 'assinou por fora');
    expect(RottaHubAPI.outsideSignature).not.toHaveBeenCalled();
    expect(wrapper.find('[aria-pressed="true"]').text()).toContain(
      'contrato.pdf'
    );
    await press(wrapper, 'Marcar como assinado');
    expect(RottaHubAPI.outsideSignature).toHaveBeenCalledWith(7, 'e', {
      op: 'mark',
      way: 'gov',
      message_id: 5,
    });
    expect(dispatch).toHaveBeenCalledWith('contacts/updateContact', { id: 7 });
  });

  it('works without a PDF, once somebody says how it was signed', async () => {
    RottaHubAPI.outsidePapers.mockRejectedValue(new Error('offline'));
    const wrapper = build({ state: 'expired' });
    await press(wrapper, 'assinou por fora');
    expect(wrapper.find('.is-good').attributes('disabled')).toBeDefined();
    await press(wrapper, 'Papel');
    await press(wrapper, 'Marcar como assinado');
    expect(RottaHubAPI.outsideSignature).toHaveBeenCalledWith(7, 'e', {
      op: 'mark',
      way: 'paper',
      message_id: null,
    });
  });

  it('shows who marked it and undoes only after asking', async () => {
    const wrapper = build({
      state: 'signed',
      outside: { way: 'gov', by: 'Ana', at: '2027-01-01T13:00:00Z' },
    });
    expect(wrapper.text()).toContain('Assinado pelo GOV.BR');
    expect(wrapper.text()).toContain('Marcado por Ana');
    await press(wrapper, 'Desfazer');
    expect(RottaHubAPI.outsideSignature).not.toHaveBeenCalled();
    await press(wrapper, 'Tirar a marca');
    expect(RottaHubAPI.outsideSignature).toHaveBeenCalledWith(7, 'e', {
      op: 'undo',
    });
  });

  it('tells why it was refused and stays open', async () => {
    RottaHubAPI.outsideSignature.mockRejectedValue({
      response: { data: { error: 'O contrato deste frete já está assinado.' } },
    });
    const wrapper = build({ state: 'sent' });
    await press(wrapper, 'assinou por fora');
    await press(wrapper, 'Marcar como assinado');
    expect(wrapper.find('[role="alert"]').text()).toContain('já está assinado');
    expect(useAlert).not.toHaveBeenCalled();
  });
});

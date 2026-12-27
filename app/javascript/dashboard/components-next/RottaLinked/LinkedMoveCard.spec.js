import { flushPromises, mount } from '@vue/test-utils';
import LinkedMoveCard from './LinkedMoveCard.vue';
import LinkedMoveBar from './LinkedMoveBar.vue';
import API from 'dashboard/api/rottaLinkedMoves';

const push = vi.fn();
const alert = vi.fn();
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables', () => ({ useAlert: text => alert(text) }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: { value: 3 } }),
}));
vi.mock('dashboard/api/rottaLinkedMoves', () => ({
  default: {
    links: vi.fn(),
    people: vi.fn(),
    link: vi.fn(),
    undo: vi.fn(),
    allow: vi.fn(),
  },
}));

const person = {
  contact_id: 7,
  name: 'Ana Teste',
  conversation_id: 55,
  role: 'quoted',
  state: 'confirmed',
  relation: 'esposa',
  stage: 'Orçamento feito',
  move: { price: 4850, route: 'Santo André/SP para Curitiba/PR' },
};
const contact = (links = [], id = 1) => ({
  id,
  name: 'Zé Teste',
  custom_attributes: { rotta_linked_quotes: { links } },
});
const button = (view, text) =>
  view.findAll('button').find(item => item.text().includes(text));
const linked = contact([{ contact_id: 7, state: 'confirmed', role: 'quoted' }]);

describe('LinkedMoveCard', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    API.links.mockResolvedValue({ data: { links: [person] } });
  });
  afterEach(() => vi.useRealTimers());

  it('asks nothing of the server for a client without links', async () => {
    const view = mount(LinkedMoveCard, { props: { contact: contact() } });
    await flushPromises();
    expect(API.links).not.toHaveBeenCalled();
    expect(view.text()).toBe('Outra pessoa trata desta mudança');
  });

  it('shows who asked for the quote and opens the conversation', async () => {
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    expect(view.text()).toContain('Ana Teste');
    expect(view.text()).toContain('Fez o orçamento (esposa)');
    expect(view.text()).toContain('R$ 4.850,00');
    expect(button(view, 'Confirmar vínculo')).toBeUndefined();
    await button(view, 'Abrir conversa').trigger('click');
    expect(push.mock.calls[0][0]).toContain('accounts/3/conversations/55');
  });

  it('confirms a doubt', async () => {
    API.links.mockResolvedValue({
      data: { links: [{ ...person, state: 'doubt', why: 'nome' }] },
    });
    API.link.mockResolvedValue({ data: { links: [person] } });
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    expect(view.text()).toContain('Conferir');
    await button(view, 'Confirmar vínculo').trigger('click');
    await flushPromises();
    expect(API.link).toHaveBeenCalledWith(1, 7);
    expect(view.text()).not.toContain('Conferir');
  });

  it('shows who asked for secrecy, and takes the mark off in two clicks', async () => {
    vi.useFakeTimers();
    API.allow.mockResolvedValue({ data: { links: [] } });
    const marked = contact();
    marked.custom_attributes.rotta_linked_quotes.private = {
      at: '2026-12-27T10:00:00-03:00',
    };
    const view = mount(LinkedMoveCard, { props: { contact: marked } });
    expect(view.text()).toContain('Pediu sigilo');
    expect(view.text()).toContain('em 27/12');
    expect(button(view, 'Outra pessoa trata')).toBeUndefined();
    await button(view, 'Tirar a marca').trigger('click');
    expect(API.allow).not.toHaveBeenCalled();
    vi.advanceTimersByTime(500);
    await button(view, 'Liberar').trigger('click');
    await flushPromises();
    expect(API.allow).toHaveBeenCalledWith(1);
    expect(view.text()).not.toContain('Pediu sigilo');
  });

  it('does not say on the other side that there was a request', async () => {
    API.links.mockResolvedValue({
      data: { links: [{ ...person, state: 'doubt', why: 'reservado' }] },
    });
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    expect(view.text()).toContain('Abra as duas conversas');
    expect(view.text()).not.toMatch(/sigilo|segredo/i);
  });

  it('undoes only after the second click', async () => {
    vi.useFakeTimers();
    API.undo.mockResolvedValue({ data: { links: [] } });
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    await button(view, 'Desfazer').trigger('click');
    expect(API.undo).not.toHaveBeenCalled();
    vi.advanceTimersByTime(500);
    await button(view, 'Desfazer vínculo?').trigger('click');
    await flushPromises();
    expect(API.undo).toHaveBeenCalledWith(1, 7);
    expect(view.text()).not.toContain('Ana Teste');
  });

  it('keeps the link on screen when saving fails', async () => {
    vi.useFakeTimers();
    API.undo.mockRejectedValue(new Error('x'));
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    await button(view, 'Desfazer').trigger('click');
    vi.advanceTimersByTime(500);
    await button(view, 'Desfazer vínculo?').trigger('click');
    await flushPromises();
    expect(view.text()).toContain('Ana Teste');
    expect(alert).toHaveBeenCalledWith('Não consegui salvar. Tente de novo.');
  });

  it('ignores an answer that belongs to the client seen before', async () => {
    let answer;
    API.links.mockReturnValueOnce(
      new Promise(resolve => {
        answer = resolve;
      })
    );
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await view.setProps({ contact: contact([], 2) });
    answer({ data: { links: [person] } });
    await flushPromises();
    expect(view.text()).not.toContain('Ana Teste');
  });

  it('links by hand, saying who asked for the quote', async () => {
    vi.useFakeTimers();
    API.people.mockResolvedValue({
      data: {
        people: [{ contact_id: 7, name: 'Ana Teste', route: 'A para B' }],
      },
    });
    API.link.mockResolvedValue({ data: { links: [person] } });
    const view = mount(LinkedMoveCard, { props: { contact: contact() } });
    await button(view, 'Outra pessoa').trigger('click');
    await view.find('input').setValue('ana');
    vi.advanceTimersByTime(400);
    await flushPromises();
    await button(view, 'Ana Teste').trigger('click');
    await button(view, 'Zé').trigger('click');
    await view.find('input').setValue(' marido ');
    await view.find('form').trigger('submit');
    await flushPromises();
    expect(API.link).toHaveBeenCalledWith(1, 7, {
      quotedId: 1,
      relation: 'marido',
    });
    expect(view.find('form').exists()).toBe(false);
  });

  it('offers to try again when the card cannot load', async () => {
    API.links.mockRejectedValueOnce(new Error('x'));
    const view = mount(LinkedMoveCard, { props: { contact: linked } });
    await flushPromises();
    expect(view.text()).toContain('Não consegui carregar');
    await button(view, 'Tentar de novo').trigger('click');
    await flushPromises();
    expect(view.text()).toContain('Ana Teste');
  });

  it('puts one line in the conversation, and nothing without a link', async () => {
    const bar = mount(LinkedMoveBar, { props: { contact: linked } });
    await flushPromises();
    expect(API.links).toHaveBeenCalledWith(1, true);
    expect(bar.text()).toContain('Mesma mudança que Ana cotou (esposa)');
    const none = mount(LinkedMoveBar, { props: { contact: contact() } });
    await flushPromises();
    expect(none.find('section').exists()).toBe(false);
  });
});

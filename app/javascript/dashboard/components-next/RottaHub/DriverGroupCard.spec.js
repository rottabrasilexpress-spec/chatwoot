import { flushPromises, mount } from '@vue/test-utils';
import DriverGroupCard from './DriverGroupCard.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, values) => (values ? `${key} ${JSON.stringify(values)}` : key),
  }),
}));
const user = vi.hoisted(() => ({ name: 'Kelvin' }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue() }),
  useMapGetter: () => ({ value: user }),
}));
const api = vi.hoisted(() => ({ groupWelcome: vi.fn(), paymentJob: vi.fn() }));
vi.mock('dashboard/api/rottaHub', () => ({ default: api }));
vi.mock('dashboard/assets/rotta-wa/rotta-controller-whatsapp.zip?url', () => ({
  default: '/vite/assets/rotta-controller-whatsapp.zip',
}));

const DialogStub = {
  name: 'Dialog',
  props: ['title', 'description', 'width'],
  methods: { open: vi.fn(), close: vi.fn() },
  template: '<div class="guide"><slot /></div>',
};

const contact = {
  id: 9,
  phone_number: '+5511900001111',
  custom_attributes: {
    rotta_move_profile: {
      origin: 'João Pessoa/PB',
      destination: 'Palhoça/SC',
      driver_value: '2700',
    },
  },
};

const mountCard = (props = {}) =>
  mount(DriverGroupCard, {
    props: {
      contact,
      driverPhone: '(48) 99172-1470',
      driverName: 'DERMIR SOUZA',
      startOpen: true,
      ...props,
    },
    global: { stubs: { Dialog: DialogStub } },
    attachTo: document.body,
  });

const fromExtension = data =>
  window.dispatchEvent(
    new MessageEvent('message', {
      data: { source: 'rotta-wa-ext', ...data },
      origin: window.location.origin,
      source: window,
    })
  );

const button = (wrapper, label) =>
  wrapper.findAll('button').find(item => item.text().includes(label));

describe('DriverGroupCard', () => {
  let posted;
  beforeEach(() => {
    localStorage.clear();
    user.name = 'Kelvin';
    api.groupWelcome.mockReset();
    api.paymentJob.mockReset();
    delete document.documentElement.dataset.rottaWa;
    posted = [];
    vi.spyOn(window, 'postMessage').mockImplementation(message => {
      posted.push(message);
    });
  });
  afterEach(() => vi.restoreAllMocks());

  it('names the group from the route and the driver value', () => {
    const wrapper = mountCard();
    expect(wrapper.find('input[type="text"]').element.value).toBe(
      'João Pessoa - PB ▶️ Palhoça - SC (R$2.700,00)'
    );
  });

  it('offers the download and the guide while the extension is missing', () => {
    const wrapper = mountCard();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.EXT_OFF');
    expect(wrapper.find('a[download]').attributes('href')).toContain(
      'rotta-controller-whatsapp.zip'
    );
    expect(
      button(wrapper, 'ROTTA_HUB.GROUP.CREATE').attributes('disabled')
    ).toBeDefined();
  });

  it('turns on when the extension answers and sends driver, Kelvin and Caio only', async () => {
    const wrapper = mountCard();
    fromExtension({ type: 'rotta-wa:ready', version: '1.0.0' });
    await flushPromises();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.EXT_ON');

    await button(wrapper, 'ROTTA_HUB.GROUP.CREATE').trigger('click');
    const request = posted.find(message => message.type === 'rotta-wa:create');
    expect(request.job.name).toBe(
      'João Pessoa - PB ▶️ Palhoça - SC (R$2.700,00)'
    );
    const phones = request.job.participants.map(person => person.phone);
    expect(phones).toEqual(['5548991721470', '5511965927865', '5511991262866']);
    expect(phones).not.toContain('5511900001111');
    expect(request.job.welcome).toContain('Olá, meu amigo!');
    expect(request.job.welcome).toContain('Aqui é o Kelvin');
    expect(request.job.welcome).toContain('O Caio trabalha comigo');

    fromExtension({
      type: 'rotta-wa:status',
      id: request.id,
      status: 'creating',
    });
    await flushPromises();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.STEP.CREATING');

    fromExtension({
      type: 'rotta-wa:status',
      id: request.id,
      status: 'done',
      name: request.job.name,
      link: 'https://chat.whatsapp.com/abc',
      added: ['Motorista (Dermir)', 'Caio'],
      invited: [],
      missing: [],
      welcomeSent: true,
    });
    await flushPromises();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.DONE');
    expect(button(wrapper, 'ROTTA_HUB.GROUP.COPY_INVITE')).toBeTruthy();
  });

  it('asks for the driver value before creating', async () => {
    const wrapper = mountCard({
      contact: {
        custom_attributes: {
          rotta_move_profile: { origin: 'Irecê/BA', destination: 'Diadema/SP' },
        },
      },
    });
    fromExtension({ type: 'rotta-wa:ready', version: '1.0.0' });
    await flushPromises();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.NEED_VALUE');
    expect(
      button(wrapper, 'ROTTA_HUB.GROUP.CREATE').attributes('disabled')
    ).toBeDefined();
    await wrapper.find('input[inputmode="decimal"]').setValue('3.000,00');
    expect(wrapper.find('input[type="text"]').element.value).toBe(
      'Irecê - BA ▶️ Diadema - SP (R$3.000,00)'
    );
  });

  it('copies a link that carries the request', async () => {
    const writeText = vi.fn().mockResolvedValue();
    Object.assign(navigator, { clipboard: { writeText } });
    const wrapper = mountCard();
    await button(wrapper, 'ROTTA_HUB.GROUP.COPY_LINK').trigger('click');
    expect(writeText.mock.calls[0][0]).toMatch(
      /^https:\/\/web\.whatsapp\.com\/#rotta=[\w-]+$/
    );
  });

  it('says when the driver WhatsApp is missing', () => {
    const wrapper = mountCard({ driverPhone: '' });
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.NEED_PHONE');
  });

  it('saves an edited welcome and uses it for the next driver', async () => {
    vi.useFakeTimers();
    const wrapper = mountCard();
    await wrapper.find('.rg-bubble__text').trigger('click');
    const box = wrapper.find('textarea');
    await box.setValue('Oi Dermir, frete João Pessoa - PB ▶️ Palhoça - SC.');
    vi.advanceTimersByTime(600);
    wrapper.unmount();
    vi.useRealTimers();

    const next = mountCard({
      driverName: 'ANA LIMA',
      contact: {
        custom_attributes: {
          rotta_move_profile: {
            origin: 'Irecê/BA',
            destination: 'Diadema/SP',
            driver_value: '3000',
          },
        },
      },
    });
    expect(next.find('.rg-bubble__text').text()).toBe(
      'Oi Ana, frete Irecê - BA ▶️ Diadema - SP.'
    );
    expect(next.text()).toContain('ROTTA_HUB.GROUP.WELCOME_SAVED');
  });

  it('writes as whoever is logged in, with nothing to choose', () => {
    [
      ['Caio Mazine', 'Caio', 'Kelvin'],
      ['Kelvin', 'Kelvin', 'Caio'],
    ].forEach(([login, me, partner]) => {
      user.name = login;
      const wrapper = mountCard();
      const text = wrapper.find('.rg-bubble__text').text();
      expect(text).toContain(`Aqui é o ${me}`);
      expect(text).toContain(`O ${partner} trabalha comigo`);
      expect(wrapper.find('.rg-me').text()).toContain(me);
      expect(wrapper.find('[role="radiogroup"]').exists()).toBe(false);
      wrapper.unmount();
    });
  });

  it('asks who is creating the group on a shared login', async () => {
    user.name = 'Capital Bridge';
    const wrapper = mountCard();
    fromExtension({ type: 'rotta-wa:ready', version: '1.0.0' });
    await flushPromises();
    expect(wrapper.text()).toContain('ROTTA_HUB.GROUP.NEED_CREATOR');
    await button(wrapper, 'Caio').trigger('click');
    expect(wrapper.text()).not.toContain('ROTTA_HUB.GROUP.NEED_CREATOR');
    expect(
      button(wrapper, 'ROTTA_HUB.GROUP.CREATE').attributes('disabled')
    ).toBeUndefined();
  });

  it('rewrites the welcome with the AI and lets the person undo it', async () => {
    vi.useFakeTimers();
    api.groupWelcome.mockResolvedValue({ data: { job_id: 'j1' } });
    api.paymentJob.mockResolvedValue({
      data: {
        status: 'done',
        result: { text: 'Oi, meu amigo! *Versão nova* do Kelvin.', style: 'x' },
      },
    });
    const wrapper = mountCard();
    const before = wrapper.find('.rg-bubble__text').text();
    await button(wrapper, 'ROTTA_HUB.GROUP.REWRITE').trigger('click');
    await vi.advanceTimersByTimeAsync(1500);
    expect(api.groupWelcome.mock.calls[0][0]).toMatchObject({
      creator: 'Kelvin',
      places: ['João Pessoa - PB', 'Palhoça - SC'],
    });
    expect(wrapper.find('.rg-bubble__text').text()).toBe(
      'Oi, meu amigo! Versão nova do Kelvin.'
    );
    await button(wrapper, 'ROTTA_HUB.GROUP.UNDO').trigger('click');
    expect(wrapper.find('.rg-bubble__text').text()).toBe(before);
    vi.useRealTimers();
  });

  it('keeps the message when the AI refuses', async () => {
    vi.useFakeTimers();
    api.groupWelcome.mockResolvedValue({ data: { job_id: 'j1' } });
    api.paymentJob.mockResolvedValue({
      data: { status: 'failed', error: 'A IA não manteve tudo.' },
    });
    const wrapper = mountCard();
    const before = wrapper.find('.rg-bubble__text').text();
    await button(wrapper, 'ROTTA_HUB.GROUP.REWRITE').trigger('click');
    await vi.advanceTimersByTimeAsync(1500);
    vi.useRealTimers();
    await flushPromises();
    expect(wrapper.text()).toContain('A IA não manteve tudo.');
    expect(wrapper.find('.rg-bubble__text').text()).toBe(before);
  });
});

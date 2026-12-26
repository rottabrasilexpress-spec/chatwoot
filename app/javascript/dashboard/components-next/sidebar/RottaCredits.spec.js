import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import RottaCredits from './RottaCredits.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { REFRESH_EVERY } from 'dashboard/composables/useOpenRouterCredits';
import messages from 'dashboard/i18n/locale/pt_BR/rottaCredits.json';

vi.mock('dashboard/api/rottaHub', () => ({ default: { aiCredits: vi.fn() } }));

const reading = (extra = {}) => ({
  remaining: 17.72,
  spent_today: 1.25,
  daily_average: null,
  days_left: 4.4,
  percent: 31,
  level: 'medium',
  updated_at: new Date().toISOString(),
  ...extra,
});

let wrapper;
const render = async (props = {}) => {
  wrapper = mount(RottaCredits, {
    props,
    attachTo: document.body,
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'pt_BR',
          messages: { pt_BR: messages },
        }),
      ],
      stubs: {
        TeleportWithDirection: { template: '<div><slot /></div>' },
        Transition: false,
      },
    },
  });
  await flushPromises();
  return wrapper;
};
const text = node => node.text().replace(/\s+/g, ' ');
const trigger = () => wrapper.get('[data-testid="rotta-credits-trigger"]');

describe('RottaCredits', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['setInterval', 'clearInterval', 'Date'] });
    RottaHubAPI.aiCredits.mockReset().mockResolvedValue({ data: reading() });
  });

  afterEach(() => {
    wrapper?.unmount();
    vi.useRealTimers();
  });

  it('shows the balance with the colour of its level', async () => {
    await render();
    expect(text(trigger())).toBe('CréditosUS$ 17,72');
    expect(trigger().classes()).toContain('is-medium');
    expect(trigger().attributes('aria-label')).toContain('Saldo intermediário');
  });

  it('keeps the balance on the collapsed menu', async () => {
    await render({ isCollapsed: true });
    expect(text(trigger())).toBe('$ 17');
  });

  it('shows only the percentage to who does not receive the amounts', async () => {
    const others = reading();
    ['remaining', 'spent_today', 'daily_average'].forEach(
      key => delete others[key]
    );
    RottaHubAPI.aiCredits.mockResolvedValue({ data: others });
    await render();
    expect(text(trigger())).toBe('Créditos31%');
    expect(trigger().classes()).toContain('is-medium');
    await trigger().trigger('click');
    const panel = wrapper.get('[role="dialog"]');
    expect(text(panel)).toContain('Dura cerca de 4 dias');
    expect(text(panel)).not.toMatch(/\$|Adicionar/);
    expect(panel.find('dl').exists()).toBe(false);
  });

  it('reads again from time to time and on the button', async () => {
    await render();
    expect(RottaHubAPI.aiCredits).toHaveBeenLastCalledWith(false);

    RottaHubAPI.aiCredits.mockResolvedValue({
      data: reading({
        remaining: 2.1,
        days_left: 0.5,
        percent: 4,
        level: 'low',
      }),
    });
    vi.advanceTimersByTime(REFRESH_EVERY);
    await flushPromises();
    expect(trigger().classes()).toContain('is-low');

    await trigger().trigger('click');
    RottaHubAPI.aiCredits.mockResolvedValue({
      data: reading({
        remaining: 102,
        days_left: 25.5,
        percent: 100,
        level: 'good',
      }),
    });
    await wrapper.get('[data-testid="rotta-credits-refresh"]').trigger('click');
    await flushPromises();
    expect(RottaHubAPI.aiCredits).toHaveBeenLastCalledWith(true);
    expect(trigger().classes()).toContain('is-good');
    expect(text(wrapper.get('[role="dialog"]'))).toContain(
      'Dura cerca de 25 dias no ritmo atual'
    );
  });

  it('keeps the last balance and says it could not refresh', async () => {
    await render();
    await trigger().trigger('click');
    RottaHubAPI.aiCredits.mockRejectedValue(new Error('502'));
    await wrapper.get('[data-testid="rotta-credits-refresh"]').trigger('click');
    await flushPromises();
    expect(text(trigger())).toContain('17,72');
    expect(text(wrapper.get('[role="alert"]'))).toContain('último saldo lido');
  });

  it('does not invent a balance when nothing was read', async () => {
    RottaHubAPI.aiCredits.mockRejectedValue(new Error('502'));
    await render();
    expect(text(trigger())).toBe('Créditos');
    await trigger().trigger('click');
    expect(text(wrapper.get('[role="dialog"]'))).toContain('Sem leitura');
    expect(text(wrapper.get('[role="alert"]'))).toContain('Atualizar');
  });

  it('closes with Escape and with a click outside', async () => {
    await render();
    await trigger().trigger('click');
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    await flushPromises();
    expect(trigger().attributes('aria-expanded')).toBe('false');
    await trigger().trigger('click');
    document.body.dispatchEvent(new Event('pointerdown', { bubbles: true }));
    await flushPromises();
    expect(trigger().attributes('aria-expanded')).toBe('false');
  });
});

import { mount, flushPromises } from '@vue/test-utils';
import DriverValueEdit from './DriverValueEdit.vue';

const dispatch = vi.fn();
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));

const contact = (value, extra = {}) => ({
  id: 7,
  custom_attributes: {
    rotta_move_profile: {
      origin: 'Santos, SP',
      destination: 'Natal, RN',
      driver_value: value,
    },
    ...extra,
  },
});
const open = (value, extra) =>
  mount(DriverValueEdit, {
    props: { contact: contact(value, extra), freightId: 'f1' },
    attachTo: document.body,
  });

describe('DriverValueEdit', () => {
  beforeEach(() => {
    dispatch.mockReset().mockResolvedValue();
  });

  it('saves only with the button and gives the new name of the group', async () => {
    const card = open('R$ 6.000,00');
    await card.find('.dv__value').trigger('click');
    await card.find('input').setValue('650000');
    expect(card.find('input').element.value).toBe('R$ 6.500,00');
    expect(dispatch).not.toHaveBeenCalled();
    await card.find('form').trigger('submit');
    await flushPromises();
    const [, payload] = dispatch.mock.calls[0];
    expect(payload.customAttributes).toMatchObject({
      rotta_move_profile: { driver_value: 'R$6.500,00', origin: 'Santos, SP' },
      rotta_profile_typed_now: ['driver_value'],
    });
    expect(card.text()).toContain('(R$6.500,00)');
    expect(card.emitted('saved')).toHaveLength(1);
  });

  it('asks for the first value without talking about a group', async () => {
    const card = open('');
    expect(card.text()).toContain('Colocar valor');
    await card.find('.dv__value').trigger('click');
    expect(card.find('[type="submit"]').element.disabled).toBe(true);
    await card.find('input').setValue('300000');
    await card.find('form').trigger('submit');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledTimes(1);
    expect(card.find('.dv__note').exists()).toBe(false);
  });

  it('cancels, keeps the same value quiet and says when it failed', async () => {
    const card = open('R$ 6.000,00');
    await card.find('.dv__value').trigger('click');
    await card.find('input').trigger('keydown', { key: 'Escape' });
    expect(card.find('form').exists()).toBe(false);
    await card.find('.dv__value').trigger('click');
    await card.find('form').trigger('submit');
    await flushPromises();
    expect(dispatch).not.toHaveBeenCalled();
    dispatch.mockRejectedValue(new Error('fora'));
    await card.find('.dv__value').trigger('click');
    await card.find('input').setValue('700000');
    await card.find('form').trigger('submit');
    await flushPromises();
    expect(card.find('[role="alert"]').text()).toContain('não foi salvo');
  });

  it('leaves the value of a finished move alone', () => {
    const card = open('R$ 9.000,00', {
      rotta_moves: {
        current: { freight_id: 'f2' },
        past: [{ freight_id: 'f1', profile: { driver_value: 'R$ 4.000,00' } }],
      },
    });
    expect(card.find('.dv__value').exists()).toBe(false);
    expect(card.text()).toBe('R$ 4.000,00');
  });
});

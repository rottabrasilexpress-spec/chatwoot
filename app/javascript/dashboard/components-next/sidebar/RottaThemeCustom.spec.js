import { mount } from '@vue/test-utils';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';
import {
  CUSTOM_FIELDS,
  CUSTOM_STARTS,
} from 'dashboard/helper/rottaCustomTheme';
import RottaThemeCustom from './RottaThemeCustom.vue';

vi.mock('dashboard/composables/useUISettings');
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const updateUISettings = vi.fn();
const colors = () => useRottaTheme().customColors.value;

describe('RottaThemeCustom', () => {
  let wrapper;
  const option = (part, id) =>
    wrapper.find(`[data-part="${part}"] input[value="${id}"]`);

  beforeEach(() => {
    localStorage.clear();
    updateUISettings.mockClear();
    useUISettings.mockReturnValue({ updateUISettings });
    window.matchMedia = vi.fn().mockReturnValue({ matches: false });
    useRottaTheme().loadSavedTheme('personalizada', CUSTOM_STARTS.nevoa);
    wrapper = mount(RottaThemeCustom, { props: { mode: 'light' } });
  });
  afterEach(() => wrapper.unmount());

  it('shows every part with its own colours and the pick marked', () => {
    const rows = wrapper.findAll('[data-part]');
    expect(rows.map(row => row.attributes('data-part'))).toEqual(
      CUSTOM_FIELDS.map(({ id }) => id)
    );
    CUSTOM_FIELDS.forEach(({ id, options }, i) => {
      expect(rows[i].findAll('input')).toHaveLength(options.length);
      expect(option(id, CUSTOM_STARTS.nevoa[id]).element.checked).toBe(true);
    });
  });

  it('changes only the part that was clicked', async () => {
    await option('out', 'trigo').setValue();
    expect(colors()).toEqual({ ...CUSTOM_STARTS.nevoa, out: 'trigo' });
    expect(updateUISettings).toHaveBeenCalledOnce();
    expect(wrapper.find('[data-part="out"]').text()).toContain('Trigo');
  });

  it('takes "start over" back', async () => {
    await option('side', 'mata').setValue();
    const mine = colors();
    const button = wrapper.find('footer button');
    await button.trigger('click');
    expect(colors()).toEqual(CUSTOM_STARTS.atual);
    expect(button.text()).toBe('ROTTA_THEME.CUSTOM.UNDO');
    await button.trigger('click');
    expect(colors()).toEqual(mine);
    expect(button.text()).toBe('ROTTA_THEME.CUSTOM.START_OVER');
  });
});

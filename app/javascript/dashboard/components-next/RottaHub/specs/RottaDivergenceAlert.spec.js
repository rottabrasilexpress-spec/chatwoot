import { mount } from '@vue/test-utils';
import RottaDivergenceAlert from '../RottaDivergenceAlert.vue';

const item = {
  topic: 'Data',
  draft: 'coleta no dia 20',
  said: 'não consigo coletar no dia 20',
  said_by: 'cliente',
  said_at: '2026-12-14T15:00:00Z',
  why: 'O cliente disse que não pode no dia 20.',
};

describe('RottaDivergenceAlert', () => {
  const mountAlert = () =>
    mount(RottaDivergenceAlert, {
      attachTo: document.body,
      global: { stubs: { teleport: true } },
    });

  it('shows what the agent will send next to what was said and resolves "edit"', async () => {
    const wrapper = mountAlert();
    const choice = wrapper.vm.open([item]);
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Isso contradiz a conversa');
    expect(wrapper.text()).toContain('coleta no dia 20');
    expect(wrapper.text()).toContain('O cliente disse');
    await wrapper.find('.rotta-div__fix').trigger('click');
    await expect(choice).resolves.toBe('edit');
    wrapper.unmount();
  });

  it('resolves "send" only from the explicit button', async () => {
    const wrapper = mountAlert();
    const choice = wrapper.vm.open([item]);
    await wrapper.vm.$nextTick();
    await wrapper.find('.rotta-div__send').trigger('click');
    await expect(choice).resolves.toBe('send');
    wrapper.unmount();
  });

  it('Esc means correct the message', async () => {
    const wrapper = mountAlert();
    const choice = wrapper.vm.open([item]);
    await wrapper.vm.$nextTick();
    await wrapper
      .find('[role="alertdialog"]')
      .trigger('keydown', { key: 'Escape' });
    await expect(choice).resolves.toBe('edit');
    wrapper.unmount();
  });
});

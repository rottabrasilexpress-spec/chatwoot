import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import CardLabels from './CardLabels.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () =>
    ref([
      { id: 1, title: 'segundo-contato', color: '#f59e0b' },
      { id: 2, title: 'cliente-vip', color: '#16a34a' },
    ]),
}));

describe('CardLabels', () => {
  it('shows the readable label name instead of the label slug', () => {
    const wrapper = mount(CardLabels, {
      props: { conversationLabels: ['segundo-contato', 'cliente-vip'] },
      global: {
        directives: { resize: {} },
        stubs: {
          'fluent-icon': true,
          'woot-label': {
            props: ['title'],
            template: '<span class="label">{{ title }}</span>',
          },
        },
      },
    });

    const names = wrapper.findAll('.label').map(label => label.text());
    expect(names).toEqual(['Segundo contato', 'Cliente Vip']);
  });
});

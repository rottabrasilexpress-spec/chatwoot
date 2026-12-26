import { mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import { useStoreGetters } from '../store';

const setup = () => {
  const read = vi.fn(state => state.count);
  const unused = vi.fn(() => 1);
  const store = createStore({
    state: { count: 1 },
    getters: { 'labels/getCount': read, unused },
    mutations: {
      add(state) {
        state.count += 1;
      },
    },
  });
  let getters;
  mount(
    {
      setup() {
        getters = useStoreGetters();
        return () => null;
      },
    },
    { global: { plugins: [store] } }
  );
  return { store, getters, unused };
};

describe('useStoreGetters', () => {
  it('gives a live value and the same computed on every read', () => {
    const { store, getters } = setup();
    const count = getters['labels/getCount'];
    expect(count.value).toBe(1);
    store.commit('add');
    expect(count.value).toBe(2);
    expect(getters['labels/getCount']).toBe(count);
  });

  it('is undefined for a getter that does not exist', () => {
    expect(setup().getters.missing).toBeUndefined();
  });

  it('does not touch getters nobody reads', () => {
    const { getters, unused } = setup();
    expect(getters['labels/getCount'].value).toBe(1);
    expect(unused).not.toHaveBeenCalled();
  });
});

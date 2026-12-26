import { computed, unref } from 'vue';
import { getCurrentInstance } from 'vue';

export const useStore = () => {
  const vm = getCurrentInstance();
  if (!vm) throw new Error('must be called in setup');
  return vm.proxy.$store;
};

// Each getter becomes a computed only when it is read. Creating all of them up
// front cost hundreds of computeds per caller, and every message bubble calls
// this (labels, UI settings).
export const useStoreGetters = () => {
  const store = useStore();
  return new Proxy(
    {},
    {
      get(cache, getter) {
        if (typeof getter !== 'string' || !(getter in store.getters)) {
          return undefined;
        }
        if (!cache[getter]) {
          cache[getter] = computed(() => store.getters[getter]);
        }
        return cache[getter];
      },
    }
  );
};

export const useMapGetter = key => {
  const store = useStore();
  return computed(() => store.getters[key]);
};

export const useFunctionGetter = (key, ...args) => {
  const store = useStore();
  return computed(() => {
    const unrefedArgs = args.map(arg => unref(arg));
    return store.getters[key](...unrefedArgs);
  });
};

import { computed, reactive, toValue, watch } from 'vue';
import { useStore } from 'vuex';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { HUB_ATTRIBUTE, readHubTrail } from 'dashboard/helper/rottaHubTrail';

// Contacts already asked for this session: the periodic sync covers retries.
const requested = new Set();
// Contacts whose first lookup is still running, for the loading state.
const syncing = reactive(new Set());
// Freight picked per contact, shared by the header, the panel and the list.
const selectedFreight = reactive({});

const syncContactTrail = async (store, contact) => {
  const id = contact?.id;
  if (!id || requested.has(id)) return;
  if (contact.custom_attributes?.[HUB_ATTRIBUTE]) return;
  if (!String(contact.phone_number || '').startsWith('+55')) return;

  requested.add(id);
  syncing.add(id);
  try {
    const { data } = await RottaHubAPI.refresh(id);
    const current = store.getters['contacts/getContact'](id) || {};
    if (data?.contact) {
      store.dispatch('contacts/updateContact', { ...current, ...data.contact });
    }
  } catch (error) {
    // Hub unreachable or not configured yet: the trail stays hidden.
  } finally {
    syncing.delete(id);
  }
};

export function useRottaHubTrail(contactSource, { sync = false } = {}) {
  const store = useStore();
  const contact = computed(() => toValue(contactSource) || {});
  const trail = computed(() => readHubTrail(contact.value));
  const freights = computed(() => trail.value?.freights || []);
  const freight = computed(() => {
    const chosen = selectedFreight[contact.value.id];
    return (
      freights.value.find(item => item.id === chosen) ||
      freights.value[0] ||
      null
    );
  });

  const selectFreight = freightId => {
    if (contact.value.id) selectedFreight[contact.value.id] = freightId;
  };

  if (sync) {
    watch(
      () => contact.value.id,
      () => syncContactTrail(store, contact.value),
      { immediate: true }
    );
  }

  const isSyncing = computed(() => syncing.has(contact.value.id));

  return { contact, trail, freights, freight, selectFreight, isSyncing };
}

import { onScopeDispose, ref, watch } from 'vue';
import RottaLinkedMovesAPI from 'dashboard/api/rottaLinkedMoves';
import { linkSignature } from 'dashboard/helper/rottaLinkedMoves';

// The people linked to a contact, read again when a link changes. A contact
// without links asks the server for nothing.
export const useLinkedMoves = (contact, { brief = false } = {}) => {
  const links = ref([]);
  const status = ref('idle');
  let turn = 0;

  const show = list => {
    turn += 1;
    links.value = list || [];
    status.value = 'ready';
  };

  const load = async () => {
    turn += 1;
    const mine = turn;
    const { id } = contact() || {};
    if (!id || !linkSignature(contact())) {
      links.value = [];
      status.value = 'idle';
      return;
    }
    status.value = 'loading';
    try {
      const { data } = await RottaLinkedMovesAPI.links(id, brief);
      if (mine === turn) show(data.links);
    } catch {
      if (mine === turn) status.value = 'error';
    }
  };

  watch(
    () => contact()?.id,
    () => {
      links.value = [];
    }
  );
  watch(() => [contact()?.id, linkSignature(contact())].join('#'), load, {
    immediate: true,
  });
  onScopeDispose(() => {
    turn += 1;
  });
  return { links, status, load, show };
};

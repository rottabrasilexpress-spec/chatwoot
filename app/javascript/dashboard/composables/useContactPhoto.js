import { onBeforeUnmount, ref, unref, watch } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';

// The contact's WhatsApp photo in full size. Chatwoot keeps only the 96px
// preview, so the viewer opens with it and swaps in the full photo once the
// hub endpoint returns it. Nothing is fetched until load() is called.
export const useContactPhoto = contact => {
  const fullUrl = ref('');
  let requestedId = null;

  const revoke = () => {
    if (fullUrl.value) URL.revokeObjectURL(fullUrl.value);
    fullUrl.value = '';
  };

  const load = async () => {
    const id = unref(contact)?.id;
    if (!id || requestedId === id) return;
    requestedId = id;
    try {
      const response = await RottaHubAPI.contactPhoto(id);
      const blob = response?.data;
      if (requestedId !== id || !(blob instanceof Blob) || !blob.size) return;
      if (!blob.type.startsWith('image/')) return;
      revoke();
      fullUrl.value = URL.createObjectURL(blob);
    } catch (error) {
      requestedId = null;
    }
  };

  watch(
    () => unref(contact)?.id,
    () => {
      revoke();
      requestedId = null;
    }
  );
  onBeforeUnmount(revoke);

  return { fullUrl, load };
};

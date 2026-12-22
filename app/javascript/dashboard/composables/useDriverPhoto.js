import { onBeforeUnmount, ref, toValue, watch } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';

// The driver's WhatsApp photo, or '' while it loads, when it is hidden and
// when WhatsApp does not answer: the card then keeps the initials.
export const useDriverPhoto = phone => {
  const url = ref('');
  let current = '';

  const clear = () => {
    if (url.value) URL.revokeObjectURL(url.value);
    url.value = '';
  };

  watch(
    () => String(toValue(phone) || '').replace(/\D/g, ''),
    async digits => {
      if (digits === current) return;
      current = digits;
      clear();
      if (digits.length < 10) return;
      try {
        const { data } = await RottaHubAPI.driverPhoto(digits);
        // Another driver was picked meanwhile: this photo is not theirs.
        if (current !== digits) return;
        if (!(data instanceof Blob) || !data.size) return;
        if (!data.type.startsWith('image/')) return;
        url.value = URL.createObjectURL(data);
      } catch (error) {
        // Only a detail: the initials stay.
      }
    },
    { immediate: true }
  );
  onBeforeUnmount(() => {
    current = '';
    clear();
  });

  return url;
};

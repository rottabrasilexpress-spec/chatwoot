import { computed, ref, watch } from 'vue';
import { farTotalText } from 'dashboard/helper/rottaPayments';

// The first click on a total far from the current one only asks; the second
// saves. Another value asks again. A double click is not a confirmation.
const GUARD_MS = 400;

export const useFarTotal = (current, next) => {
  const askedAt = ref(0);
  const farText = computed(() => farTotalText(current.value, next.value));
  const isAsking = computed(() => Boolean(askedAt.value && farText.value));
  watch([current, next], () => {
    askedAt.value = 0;
  });
  const isConfirmed = () => {
    if (!farText.value) return true;
    if (!askedAt.value) {
      askedAt.value = Date.now();
      return false;
    }
    return Date.now() - askedAt.value >= GUARD_MS;
  };
  return { farText, isAsking, isConfirmed };
};

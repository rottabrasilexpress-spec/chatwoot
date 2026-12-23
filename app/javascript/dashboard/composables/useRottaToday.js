import { onMounted, onUnmounted, ref } from 'vue';
import { todayInBrazil } from 'dashboard/helper/rottaPickup';

// Today in Brasília, kept right through midnight and after the computer
// sleeps, wherever the browser is.
export const useRottaToday = () => {
  const today = ref(todayInBrazil());
  const check = () => {
    const now = todayInBrazil();
    if (now !== today.value) today.value = now;
  };
  let timer;
  onMounted(() => {
    timer = window.setInterval(check, 60000);
    document.addEventListener('visibilitychange', check);
  });
  onUnmounted(() => {
    window.clearInterval(timer);
    document.removeEventListener('visibilitychange', check);
  });
  return today;
};

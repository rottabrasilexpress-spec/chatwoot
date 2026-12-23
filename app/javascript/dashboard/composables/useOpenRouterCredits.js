import { onMounted, onScopeDispose, readonly, ref, watch } from 'vue';
import { useDocumentVisibility, useIntervalFn } from '@vueuse/core';
import RottaHubAPI from 'dashboard/api/rottaHub';

export const REFRESH_EVERY = 5 * 60 * 1000;

/**
 * The OpenRouter balance: read on arrival, every REFRESH_EVERY while the tab
 * is on screen, when the person comes back to it, and on "Atualizar".
 */
export const useOpenRouterCredits = () => {
  const credits = ref(null);
  const hasFailed = ref(false);
  const isLoading = ref(false);
  const visibility = useDocumentVisibility();
  let askedAt = 0;
  let isGone = false;

  const load = async ({ refresh = false } = {}) => {
    if (isLoading.value) return;
    isLoading.value = true;
    askedAt = Date.now();
    try {
      const { data } = await RottaHubAPI.aiCredits(refresh);
      if (isGone) return;
      credits.value = data;
      // The server kept the last reading because OpenRouter did not answer.
      hasFailed.value = Boolean(data.error);
    } catch {
      hasFailed.value = true;
    } finally {
      isLoading.value = false;
    }
  };

  useIntervalFn(() => {
    if (visibility.value === 'visible') load();
  }, REFRESH_EVERY);

  watch(visibility, state => {
    if (state === 'visible' && Date.now() - askedAt >= REFRESH_EVERY) load();
  });

  onMounted(() => load());
  onScopeDispose(() => {
    isGone = true;
  });

  return {
    credits: readonly(credits),
    hasFailed: readonly(hasFailed),
    isLoading: readonly(isLoading),
    refresh: () => load({ refresh: true }),
  };
};

import { ref } from 'vue';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import RottaHubAPI from 'dashboard/api/rottaHub';

const JOB_POLL_MS = 1200;
const JOB_LIMIT_MS = 150_000;
const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

const errorText = (error, fallback) =>
  error?.response?.data?.error || error?.message || fallback;

export const runPaymentJob = async (start, isActive = () => true) => {
  const { data } = await start();
  const limit = Date.now() + JOB_LIMIT_MS;
  while (isActive() && Date.now() < limit) {
    // eslint-disable-next-line no-await-in-loop
    await wait(JOB_POLL_MS);
    // eslint-disable-next-line no-await-in-loop
    const { data: job } = await RottaHubAPI.paymentJob(data.job_id);
    if (job.status === 'done') return job.result;
    if (job.status === 'failed')
      throw Object.assign(new Error(job.error), { isJob: true });
  }
  if (!isActive()) return null;
  throw new Error('Demorou mais que o esperado. Tente de novo.');
};

// Everything the Financeiro window saves: one call at a time, the contact in
// the store follows what the server answered.
export function usePaymentActions(target) {
  const store = useStore();
  const busy = ref('');
  const finance = ref(null);
  const financeError = ref('');

  const isSame = ({ contactId, freightId }) =>
    target.value.contactId === contactId &&
    target.value.freightId === freightId;

  // quiet: what is on screen stays until the new answer comes.
  const load = async ({ quiet = false } = {}) => {
    const current = { ...target.value };
    if (!quiet) finance.value = null;
    financeError.value = '';
    if (!current.contactId || !current.freightId) return;
    try {
      const { data } = await RottaHubAPI.payments(
        current.contactId,
        current.freightId
      );
      if (isSame(current)) finance.value = data;
    } catch (error) {
      if (isSame(current) && !quiet)
        financeError.value = errorText(error, 'O hub não respondeu agora.');
    }
  };

  const save = async (payload, message) => {
    if (busy.value) return false;
    const current = { ...target.value };
    busy.value = [payload.op, payload.stage || payload.cost].join(':');
    try {
      const { data } = await RottaHubAPI.updatePayment(current.contactId, {
        ...payload,
        freight_id: current.freightId,
      });
      const { contact, ...result } = data;
      if (contact) {
        const known =
          store.getters['contacts/getContact'](current.contactId) || {};
        store.dispatch('contacts/updateContact', { ...known, ...contact });
      }
      if (isSame(current)) finance.value = result;
      if (message) useAlert(message);
      return true;
    } catch (error) {
      useAlert(errorText(error, 'Não foi possível salvar. Tente de novo.'));
      return false;
    } finally {
      busy.value = '';
    }
  };

  return { busy, finance, financeError, load, save };
}

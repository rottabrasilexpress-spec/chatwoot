import RottaHubAPI from 'dashboard/api/rottaHub';

const POLL_MS = 500;
const LIMIT_MS = 150000;
const MAX_MISSES = 8;

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

// Waits for a job of the hub (reading, saving, drawing or sending) and gives
// its result. A lost answer is asked again; the job itself runs only once.
export const waitHubJob = async jobId => {
  const limit = Date.now() + LIMIT_MS;
  let misses = 0;
  /* eslint-disable no-await-in-loop */
  while (Date.now() < limit) {
    await wait(POLL_MS);
    let answer = null;
    try {
      ({ data: answer } = await RottaHubAPI.paymentJob(jobId));
    } catch (failed) {
      misses += 1;
      if (failed?.response?.status === 404 || misses > MAX_MISSES) throw failed;
    }
    if (answer?.status === 'done') return answer.result;
    if (answer?.status === 'failed')
      throw Object.assign(new Error(answer.error || 'Não deu certo agora.'), {
        code: answer.code,
        review: answer.review,
      });
  }
  /* eslint-enable no-await-in-loop */
  throw new Error('Demorou demais. Tente de novo.');
};

export const hubReason = failed => {
  if (failed?.response?.data?.error) return failed.response.data.error;
  return failed?.code === 'ERR_NETWORK' || failed?.response
    ? 'O chat não respondeu agora. Tente de novo.'
    : failed?.message;
};

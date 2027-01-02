/* global axios */
import ApiClient from './ApiClient';

// "Integração" of who is signed in.
class RottaTrainingAPI extends ApiClient {
  constructor() {
    super('rotta_training', { accountScoped: true });
  }

  save(step, done, stats) {
    return axios.post(this.url, { step, done, stats });
  }

  finish(score, total) {
    return axios.post(this.url, { finish: true, score, total });
  }
}

export default new RottaTrainingAPI();

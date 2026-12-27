/* global axios */
import ApiClient from './ApiClient';

// The notices on the phone: one of test, to this device only.
class RottaPushAPI extends ApiClient {
  constructor() {
    super('rotta_push', { accountScoped: true });
  }

  test(endpoint) {
    return axios.post(`${this.url}/test`, { endpoint });
  }
}

export default new RottaPushAPI();

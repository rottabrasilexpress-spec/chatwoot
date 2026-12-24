/* global axios */
import ApiClient from './ApiClient';

class RottaFollowUpAPI extends ApiClient {
  constructor() {
    super('rotta_follow_up', { accountScoped: true });
  }

  // Queue of the clients whose move is months away ("Mudança futura").
  // act: list | set | dispatch_now | cancel
  future(act, payload = {}) {
    return axios.post(`${this.url}/future`, { act, ...payload });
  }
}

export default new RottaFollowUpAPI();

/* global axios */
import ApiClient from './ApiClient';

// "Novidades": who of the team has already gone through each update.
class RottaNewsAPI extends ApiClient {
  constructor() {
    super('rotta_news', { accountScoped: true });
  }

  readers() {
    return axios.get(`${this.url}/readers`);
  }
}

export default new RottaNewsAPI();

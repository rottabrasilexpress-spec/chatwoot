/* global axios */
import ApiClient from './ApiClient';

// "Equipe": the people of the company and their roles.
class RottaTeamAPI extends ApiClient {
  constructor() {
    super('rotta_team', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  me() {
    return axios.get(`${this.url}/me`);
  }
}

export default new RottaTeamAPI();

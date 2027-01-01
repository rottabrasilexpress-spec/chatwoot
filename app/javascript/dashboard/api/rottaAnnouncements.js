/* global axios */
import ApiClient from './ApiClient';

// "Comunicados": what the master or the manager tells the team.
class RottaAnnouncementsAPI extends ApiClient {
  constructor() {
    super('rotta_announcements', { accountScoped: true });
  }

  list() {
    return axios.get(this.url);
  }

  // { request_id, kind, title, body, to: 'everyone' | [ids] }
  send(announcement) {
    return axios.post(this.url, announcement);
  }

  pending() {
    return axios.get(`${this.url}/pending`);
  }

  read(id) {
    return axios.post(`${this.url}/${id}/read`);
  }
}

export default new RottaAnnouncementsAPI();

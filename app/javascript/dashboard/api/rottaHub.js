/* global axios */
import ApiClient from './ApiClient';

class RottaHubAPI extends ApiClient {
  constructor() {
    super('rotta_hub', { accountScoped: true });
  }

  refresh(contactId) {
    return axios.post(`${this.url}/contacts/${contactId}/refresh`);
  }

  remind(contactId, envelopeId) {
    return axios.post(`${this.url}/remind`, {
      contact_id: contactId,
      envelope_id: envelopeId,
    });
  }

  createDraft(conversationId) {
    return axios.post(`${this.url}/drafts`, {
      conversation_id: conversationId,
    });
  }
}

export default new RottaHubAPI();

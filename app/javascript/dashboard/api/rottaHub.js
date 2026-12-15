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

  createContractDraft(conversationId, messageId) {
    return axios.post(`${this.url}/contract_drafts`, {
      conversation_id: conversationId,
      message_id: messageId,
    });
  }

  // Inventory pop-up: starts reading one driver document; the result comes
  // from driverDocument(jobId).
  readDriverDocument(payload) {
    return axios.post(`${this.url}/driver_documents`, payload);
  }

  driverDocument(jobId) {
    return axios.get(`${this.url}/driver_documents/${jobId}`);
  }

  createInventoryDraft(payload) {
    return axios.post(`${this.url}/inventory_drafts`, payload);
  }

  createDraft(conversationId) {
    return axios.post(`${this.url}/drafts`, {
      conversation_id: conversationId,
    });
  }
}

export default new RottaHubAPI();

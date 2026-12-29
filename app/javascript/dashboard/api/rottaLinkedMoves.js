/* global axios */
import ApiClient from './ApiClient';

// Two people, one move. The assistant uses POST on the same address; these are
// the team's: who is linked, search, link by hand (or confirm) and undo.
class RottaLinkedMovesAPI extends ApiClient {
  constructor() {
    super('rotta/linked_quotes', { accountScoped: true });
  }

  // brief: only what the database has, for the notice in the conversation.
  links(contactId, brief = false) {
    return axios.get(this.url, {
      params: { contact_id: contactId, ...(brief ? { brief: true } : {}) },
    });
  }

  people(contactId, q) {
    return axios.get(`${this.url}/search`, {
      params: { contact_id: contactId, q },
    });
  }

  // `phone` and `name`: somebody who is not in the chat yet.
  link(contactId, otherId, { quotedId, relation, phone, name } = {}) {
    return axios.post(`${this.url}/link`, {
      contact_id: contactId,
      other_contact_id: otherId,
      quoted_id: quotedId,
      relation,
      ...(phone ? { phone, name } : {}),
    });
  }

  // Takes off the mark of who asked for secrecy.
  allow(contactId) {
    return axios.post(`${this.url}/allow`, { contact_id: contactId });
  }

  undo(contactId, otherId) {
    return axios.post(`${this.url}/undo`, {
      contact_id: contactId,
      other_contact_id: otherId,
    });
  }
}

export default new RottaLinkedMovesAPI();

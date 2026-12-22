/* global axios */
import ApiClient from './ApiClient';

// The Pergunte para IA: decisions on its cards, feedback and what it learned.
class RottaAiAPI extends ApiClient {
  constructor() {
    super('captain/conversation_ai', { accountScoped: true });
  }

  decide({ messageId, actionId, decision, text }) {
    return axios.post(`${this.url}/decide`, {
      message_id: messageId,
      action_id: actionId,
      decision,
      ...(text && { text }),
    });
  }

  rate(messageId, rating) {
    return axios.post(`${this.url}/feedback`, {
      message_id: messageId,
      rating,
    });
  }

  textUsed(messageId, textId) {
    return axios.post(`${this.url}/feedback`, {
      message_id: messageId,
      text_id: textId,
    });
  }

  memories() {
    return axios.get(`${this.url}/memories`);
  }

  saveMemory(memory) {
    return axios.post(`${this.url}/memories`, memory);
  }

  forgetMemory(id) {
    return axios.delete(`${this.url}/memories/${id}`);
  }
}

export default new RottaAiAPI();

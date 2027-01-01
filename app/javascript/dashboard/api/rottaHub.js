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

  // "Reenviar" of an expired document. checkResend only tells who receives it;
  // resendDocument starts a job whose result comes from paymentJob(jobId).
  checkResend(contactId, envelopeId) {
    return axios.post(`${this.url}/resend_document`, {
      contact_id: contactId,
      envelope_id: envelopeId,
      check: true,
    });
  }

  resendDocument(contactId, envelopeId) {
    return axios.post(`${this.url}/resend_document`, {
      contact_id: contactId,
      envelope_id: envelopeId,
    });
  }

  // What is left on OpenRouter; refresh reads it again now.
  aiCredits(refresh = false) {
    return axios.get(`${this.url}/ai_credits`, {
      params: refresh ? { refresh: true } : {},
    });
  }

  // When the last reminder of this document went out ({ at, agent } or null).
  lastReminder(contactId, envelopeId) {
    return axios.get(`${this.url}/reminder`, {
      params: { contact_id: contactId, envelope_id: envelopeId },
    });
  }

  cancelDocument(contactId, envelopeId) {
    return axios.post(`${this.url}/cancel_document`, {
      contact_id: contactId,
      envelope_id: envelopeId,
    });
  }

  // "O cliente assinou por fora": the PDFs the client sent back, and the mark
  // ({ op: 'mark' | 'undo', way, message_id }).
  outsidePapers(contactId, envelopeId) {
    return axios.get(`${this.url}/outside_signature`, {
      params: { contact_id: contactId, envelope_id: envelopeId },
    });
  }

  outsideSignature(contactId, envelopeId, body) {
    return axios.post(`${this.url}/outside_signature`, {
      contact_id: contactId,
      envelope_id: envelopeId,
      ...body,
    });
  }

  // The PDF as a Blob: kind "original" (as sent) or "signed".
  downloadDocument(contactId, envelopeId, kind) {
    return axios.post(
      `${this.url}/download_document`,
      { contact_id: contactId, envelope_id: envelopeId, kind },
      { responseType: 'blob' }
    );
  }

  // "Fazer contrato": what the contract will get, each with its status.
  contractPreview(conversationId, messageId) {
    return axios.post(`${this.url}/contract_preview`, {
      conversation_id: conversationId,
      message_id: messageId,
    });
  }

  contractCheck(jobId) {
    return axios.get(`${this.url}/contract_preview/${jobId}`);
  }

  createContractDraft(conversationId, messageId) {
    return axios.post(`${this.url}/contract_drafts`, {
      conversation_id: conversationId,
      message_id: messageId,
    });
  }

  // The three documents made in the chat. op: files | review | progress answer
  // at once; draft | contract | read | save | driver | preview | verify | send
  // start a job (see paymentJob).
  documents(contactId, payload) {
    return axios.post(`${this.url}/contacts/${contactId}/documents`, payload);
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

  freightDriver(contactId, freightId) {
    return axios.get(`${this.url}/freight_driver`, {
      params: { contact_id: contactId, freight_id: freightId },
    });
  }

  // Driving route (distance, time and line) for the map window.
  route(origin, destination) {
    return axios.get(`${this.url}/route`, { params: { origin, destination } });
  }

  // Conflitos entre o rascunho e o que ja foi dito na conversa (antes de enviar).
  divergenceCheck(conversationId, draft, { signal } = {}) {
    return axios.post(
      `${this.url}/divergence_check`,
      { conversation_id: conversationId, draft },
      { signal, timeout: 9000 }
    );
  }

  // O atendente enviou mesmo com o alerta: registra uma linha na conversa.
  divergenceOverride(conversationId, divergences) {
    return axios.post(
      `${this.url}/divergence_override`,
      { conversation_id: conversationId, divergences },
      { timeout: 9000 }
    );
  }

  // Cubagem e veiculo do ultimo orcamento da calculadora para o contato.
  quoteCubage(contactId) {
    return axios.get(`${this.url}/contacts/${contactId}/quote_cubage`);
  }

  // Measures the item list again; starts a job (see paymentJob).
  recalculateCubage(contactId, items) {
    return axios.post(`${this.url}/contacts/${contactId}/recalculate_cubage`, {
      items,
    });
  }

  // Every quote sent to the contact ({ quotes, pending }), newest first.
  quoteHistory(contactId) {
    return axios.get(`${this.url}/contacts/${contactId}/quote_history`);
  }

  // Situacao do RNTRC na lista aberta da ANTT (found / not_found / error).
  anttStatus(rntrc) {
    return axios.get(`${this.url}/antt_status`, { params: { rntrc } });
  }

  routeInsights(origin, destination) {
    return axios.get(`${this.url}/route_insights`, {
      params: { origin, destination },
    });
  }

  // WhatsApp-style preview of a link (204 when the page has none).
  linkPreview(url) {
    return axios.get(`${this.url}/link_preview`, { params: { url } });
  }

  linkPreviewImage(url) {
    return axios.get(`${this.url}/link_preview/image`, {
      params: { url },
      responseType: 'blob',
    });
  }

  // The contact's WhatsApp photo in full size (204 when there is none).
  contactPhoto(contactId) {
    return axios.get(`${this.url}/contacts/${contactId}/photo`, {
      responseType: 'blob',
    });
  }

  // The driver's WhatsApp photo (204 when hidden or missing).
  driverPhoto(phone) {
    return axios.get(`${this.url}/driver_photo`, {
      params: { phone },
      responseType: 'blob',
    });
  }

  unlinkFreightDriver(contactId, freightId) {
    return axios.delete(`${this.url}/freight_driver`, {
      data: { contact_id: contactId, freight_id: freightId },
    });
  }

  // Financeiro: parcels, partial amounts, history and team costs of a freight.
  payments(contactId, freightId) {
    return axios.get(`${this.url}/contacts/${contactId}/payments`, {
      params: { freight_id: freightId },
    });
  }

  // Every client with the closed label and where the payments stand.
  paymentsOverview() {
    return axios.get(`${this.url}/payments_overview`);
  }

  // op: mark | received | adjust | dismiss | cost.
  updatePayment(contactId, payload) {
    return axios.post(`${this.url}/contacts/${contactId}/payments`, payload);
  }

  // Both start a job; the result comes from paymentJob(jobId).
  paymentText(contactId, payload) {
    return axios.post(
      `${this.url}/contacts/${contactId}/payment_text`,
      payload
    );
  }

  paymentScan(contactId, payload) {
    return axios.post(
      `${this.url}/contacts/${contactId}/payment_scan`,
      payload
    );
  }

  // Another wording for the driver's group welcome; also a job.
  groupWelcome(payload) {
    return axios.post(`${this.url}/group_welcome`, payload);
  }

  paymentJob(jobId) {
    return axios.get(`${this.url}/payment_jobs/${jobId}`);
  }

  // Whether the number has a WhatsApp account; nothing is sent to it.
  checkDriverWhatsapp(phone) {
    return axios.post(`${this.url}/driver_whatsapp`, { phone });
  }

  createDraft(conversationId) {
    return axios.post(`${this.url}/drafts`, {
      conversation_id: conversationId,
    });
  }
}

export default new RottaHubAPI();

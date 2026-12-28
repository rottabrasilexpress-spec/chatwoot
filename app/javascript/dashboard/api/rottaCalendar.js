/* global axios */
import ApiClient from './ApiClient';
import { coalescedGet } from './coalescedGet';

const READ_EVERY = 2000;
const READ_LIMIT = 120000;
const pause = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

// The calendar of pickups and deliveries. Every change answers with the whole
// move again, so the screen never guesses.
class RottaCalendarAPI extends ApiClient {
  constructor() {
    super('rotta_calendar', { accountScoped: true });
  }

  moves(from, to) {
    return coalescedGet(
      `${this.url}?${new URLSearchParams({ from, to }).toString()}`
    );
  }

  alerts() {
    return coalescedGet(`${this.url}/alerts`);
  }

  // "Ainda não": the whole client is quiet for this person until the morning.
  later(items) {
    return axios.post(`${this.url}/alerts/later`, {
      items: items.map(({ id, place, role, days }) => ({
        id,
        place,
        role,
        days,
      })),
    });
  }

  // The same for a move to finish ('finish') or a signature ('contract' or
  // 'inventory'); the level says how soon it comes back.
  quiet(notices) {
    return axios.post(`${this.url}/alerts/later`, { notices });
  }

  move(id) {
    return coalescedGet(`${this.url}/moves/${id}`);
  }

  // "Finalizar": Clientes Fechados becomes Finalizados, or the other way back.
  finish(id, finished) {
    return axios.patch(`${this.url}/moves/${id}/finish`, { finished });
  }

  // "Parar de cobrar": the notice of this document leaves for the whole team.
  signature(id, { doc, envelope_id: envelopeId }, stopped) {
    return axios.patch(`${this.url}/moves/${id}/signature`, {
      doc,
      envelope_id: envelopeId,
      stopped,
    });
  }

  // role: 'helper' or 'fitter'.
  crew(id, { place, role }, hired) {
    return axios.patch(`${this.url}/moves/${id}/crew`, { place, role, hired });
  }

  // "Já foi coletado", "Já foi entregue", or taking it back.
  done(id, kind, done) {
    return axios.patch(`${this.url}/moves/${id}/done`, { kind, done });
  }

  dates(id, dates, expected) {
    return axios.patch(`${this.url}/moves/${id}/dates`, { ...dates, expected });
  }

  undo(id, entryIds) {
    return axios.post(`${this.url}/moves/${id}/undo`, { entry_ids: entryIds });
  }

  answer(id, { kind, message_id: messageId }, accept, as) {
    return axios.post(`${this.url}/moves/${id}/request`, {
      kind,
      message_id: messageId,
      accept,
      as,
    });
  }

  // The AI reads the last days of the conversation again, in the background:
  // with many voice notes it takes almost a minute.
  async read(id) {
    const url = `${this.url}/moves/${id}/read`;
    await axios.post(url, {});
    const limit = Date.now() + READ_LIMIT;
    let response;
    do {
      // eslint-disable-next-line no-await-in-loop
      await pause(READ_EVERY);
      // eslint-disable-next-line no-await-in-loop
      response = await axios.get(url);
    } while (response.data.reading && Date.now() < limit);
    if (!response.data.reading) return response;
    const error = 'A leitura demorou demais. Tente de novo em instantes.';
    throw Object.assign(new Error(error), { response: { data: { error } } });
  }
}

export default new RottaCalendarAPI();

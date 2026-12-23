/* global axios */
import ApiClient from './ApiClient';
import { coalescedGet } from './coalescedGet';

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

  // "Ainda não": quiet for this person until the next reminder.
  later(items) {
    return axios.post(`${this.url}/alerts/later`, {
      items: items.map(({ id, place, days }) => ({ id, place, days })),
    });
  }

  crew(id, place, hired) {
    return axios.patch(`${this.url}/moves/${id}/crew`, { place, hired });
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

  // The AI reads the last days of the conversation again.
  read(id) {
    return axios.post(`${this.url}/moves/${id}/read`, {});
  }
}

export default new RottaCalendarAPI();

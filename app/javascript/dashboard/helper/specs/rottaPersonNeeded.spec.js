import {
  firstNameOf,
  isHold,
  personNeeded,
  waitingPerson,
} from '../rottaPersonNeeded';

const NOW = Date.parse('2026-12-26T15:00:00Z');
const info = {
  category: 'duvida_comercial',
  message_id: 5,
  applied_at: '2026-12-26T14:00:00Z',
};
const chat = (extra = {}, labels = ['caio-atencao']) => ({
  labels,
  additional_attributes: { rotta_caio_attention: { ...info, ...extra } },
});
const sent = (id, secondsAgo, extra = {}) => ({
  id,
  message_type: 1,
  status: 'sent',
  created_at: NOW / 1000 - secondsAgo,
  content_attributes: { uazapi_track_source: 'chatwoot-human' },
  ...extra,
});
const waits = (messages, extra = {}) =>
  !!waitingPerson(
    {
      ...chat(extra),
      messages,
      meta: { sender: { name: 'Nagila Exemplo' } },
    },
    NOW
  );

describe('personNeeded', () => {
  it('needs the label and nobody having answered', () => {
    expect(personNeeded(chat()).why).toBe('Tem dúvida sobre o orçamento');
    expect(personNeeded(chat({}, ['kelvin']))).toBeNull();
    expect(personNeeded(chat({ answered: { by: 'Caio' } }))).toBeNull();
  });

  it('has no reason when the label was put by hand', () => {
    const person = personNeeded({ labels: ['01-caio-atenção'] });
    expect(person.why).toBe('');
    expect(person.messageId).toBeNull();
  });

  it('says who asked for the quote of a linked move', () => {
    const reason = 'Veio falar da mudança que a esposa (Ana) cotou';
    expect(personNeeded(chat({ category: 'vinculo', reason })).why).toBe(
      reason
    );
  });

  it('shows only what the client wrote in a WhatsApp reply', () => {
    const excerpt = '> R$ 4.000 --- **Reply:** e com *seguro*?';
    expect(personNeeded(chat({ excerpt })).quote).toBe('e com seguro?');
  });

  it('does not take a number for a name', () => {
    expect(firstNameOf('Rafaela Souza')).toBe('Rafaela');
    expect(firstNameOf('+55 11 90000-0000')).toBe('');
  });
});

describe('waitingPerson', () => {
  const said = (content, extra = {}) => sent(8, 5, { content, ...extra });

  it('leaves as soon as the team answers, without asking anybody', () => {
    expect(waits([])).toBe(true);
    expect(waits([said('Vou pedir para o motorista contar certinho')])).toBe(
      false
    );
    expect(waits([said('', { attachments: [{ id: 1 }] })])).toBe(false);
  });

  it('stays with only a greeting or "um momento"', () => {
    expect(waits([said('Nagila, bom dia')])).toBe(true);
    expect(waits([said('Oi! Só um momento, já verifico')])).toBe(true);
    expect(isHold('> Oi --- **Reply:** só um minuto')).toBe(true);
    expect(isHold('Bom dia, o valor é R$ 4.000')).toBe(false);
  });

  it('ignores Isabela, notes, failed and older messages', () => {
    const text = 'O seguro já vem no valor';
    const api = { content_attributes: { uazapi_track_source: 'n8n' } };
    expect(waits([said(text, api)])).toBe(true);
    expect(waits([said(text, { private: true })])).toBe(true);
    expect(waits([said(text, { status: 'failed' })])).toBe(true);
    expect(waits([said(text, { id: 4 })])).toBe(true);
    expect(waits([sent(8, 90, { content: text })])).toBe(true);
  });
});

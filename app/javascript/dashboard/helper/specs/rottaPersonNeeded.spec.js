import { firstNameOf, personNeeded, personPhase } from '../rottaPersonNeeded';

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
const phase = (extra, messages) =>
  personPhase(personNeeded(chat(extra)), messages, NOW);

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

describe('personPhase', () => {
  it('checks what the team has just written', () => {
    expect(phase({}, [sent(8, 10)])).toBe('checking');
    expect(phase({}, [sent(8, 90)])).toBe('waiting');
  });

  it('ignores Isabela, notes and failed messages', () => {
    const api = { content_attributes: { uazapi_track_source: 'n8n' } };
    expect(phase({}, [sent(8, 10, api)])).toBe('waiting');
    expect(phase({}, [sent(8, 10, { private: true })])).toBe('waiting');
    expect(phase({}, [sent(8, 10, { status: 'failed' })])).toBe('waiting');
  });

  it('asks until somebody says it is not solved, and again for a new message', () => {
    expect(phase({ asked: 8 }, [sent(8, 30)])).toBe('asking');
    expect(phase({ asked: 8, not_yet: 8 }, [sent(8, 30)])).toBe('waiting');
    expect(phase({ asked: 9, not_yet: 8 }, [])).toBe('asking');
    expect(phase({ asked: 8 }, [sent(9, 10)])).toBe('checking');
    const again = { id: 10, message_type: 0, created_at: NOW / 1000 };
    expect(phase({ asked: 8 }, [sent(8, 30), again])).toBe('waiting');
  });
});

import {
  clientFirstName,
  clientNotice,
  noticeStatus,
} from '../hubClientNotice';

const customer = extra => ({
  role: 'customer',
  status: 'waiting',
  phone: '14991671551',
  ...extra,
});
const PHONE = '+5514991671551';
const sent = extra => ({
  state: 'sent',
  deadline_at: '2026-12-25T10:00:00-03:00',
  signers: [customer(), { role: 'driver', status: 'waiting' }],
  ...extra,
});

describe('noticeStatus', () => {
  it.each(['sending', 'sent', 'viewed', 'partial'])(
    'is ready while the client has to sign (%s)',
    state => {
      expect(noticeStatus('contract', sent({ state }), PHONE)).toBe('send');
    }
  );

  it('stops once the client signed, even with the driver missing', () => {
    const signers = [customer({ status: 'signed' }), { role: 'driver' }];
    expect(
      noticeStatus('inventory', sent({ state: 'partial', signers }), PHONE)
    ).toBe('signed');
    expect(noticeStatus('contract', sent({ state: 'signed' }), PHONE)).toBe(
      'signed'
    );
  });

  it.each(['missing', 'expired', 'refused', 'canceled', 'failed', 'archived'])(
    'has nothing to announce when the document is %s',
    state => {
      expect(noticeStatus('contract', sent({ state }), PHONE)).toBeNull();
    }
  );

  it('holds the text when the invitation went to another number', () => {
    const signers = [customer({ phone: '11900001111' })];
    expect(noticeStatus('contract', sent({ signers }), PHONE)).toBe('wrong');
  });

  it('ignores the service order: the client does not sign it', () => {
    expect(noticeStatus('service_order', sent(), PHONE)).toBeNull();
  });
});

describe('clientFirstName', () => {
  it('reads names the way the chat stores them', () => {
    expect(clientFirstName('LUIZA GAVIOLI 23/12/2026')).toBe('Luiza');
    expect(clientFirstName('érica souza')).toBe('Érica');
    expect(clientFirstName("D'Ávila")).toBe("D'Ávila");
  });

  it('leaves out what is not a name', () => {
    ['', null, '+55 11 98888-0000', '🌸 Vi', '.', 'J'].forEach(name =>
      expect(clientFirstName(name)).toBe('')
    );
  });
});

describe('clientNotice', () => {
  it('tells the client about the contract', () => {
    const text = clientNotice('contract', { name: 'VINICIUS A', doc: sent() });
    expect(text).toContain('Olá, Vinicius! Tudo bem?');
    expect(text).toContain('contrato da sua mudança');
    expect(text).toContain('*ClickSign*');
    expect(text).toContain('aqui no seu WhatsApp');
    expect(text).toContain('O link vale até *25/12*.');
    expect(text).toContain('Assim que assinar, me avise');
    expect(text).not.toContain('motorista');
  });

  it('says what the inventory holds', () => {
    const text = clientNotice('inventory', { name: 'Ana', doc: sent() });
    ['motorista', 'WhatsApp dele', 'placa', 'lista dos itens'].forEach(item =>
      expect(text).toContain(item)
    );
    expect(text).toContain('me avise antes de assinar');
  });

  it('works without a name, a phone or a deadline', () => {
    const doc = { state: 'sent', signers: [{ role: 'customer' }] };
    const text = clientNotice('contract', { name: '🌸', doc });
    expect(text).toContain('Olá! Tudo bem?');
    expect(text).not.toContain('WhatsApp');
    expect(text).not.toContain('link vale');
    expect(text).not.toMatch(/undefined|null|\n{3}/);
  });

  // "att, Rotta" in a message turns the AI on and off (n8n).
  it('never carries the text that switches the AI', () => {
    ['contract', 'inventory'].forEach(key =>
      expect(clientNotice(key, { name: 'Ana', doc: sent() })).not.toMatch(
        /att\W*\s*rotta/i
      )
    );
  });
});

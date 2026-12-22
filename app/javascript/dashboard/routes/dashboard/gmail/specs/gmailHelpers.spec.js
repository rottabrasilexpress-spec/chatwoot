import {
  documentIn,
  messageFrom,
  plainSnippet,
  senderLabel,
  threadDocument,
  threadSender,
  threadSnippet,
  threadSubject,
} from '../gmailHelpers';

describe('gmailHelpers', () => {
  it('shows who wrote instead of the first part of the address', () => {
    const label = (name, email, fromName) =>
      senderLabel({ name, email, fromName });
    expect(label('ajuda', 'ajuda@clicksign.com')).toBe('Clicksign');
    expect(label('noreply', 'noreply@email.meta.com')).toBe('Meta');
    expect(label('noreply', 'noreply@facebookmail.com')).toBe('Facebook');
    expect(label('nao-responda', 'nao-responda@infinitepay.io')).toBe(
      'InfinitePay'
    );
    expect(label('financeiro', 'financeiro@meu-chapa.com')).toBe('Meu Chapa');
    expect(label('contato', 'contato@empresa.com.br')).toBe('Empresa');
    expect(label('rottabrasilexpress', 'rottabrasilexpress@gmail.com')).toBe(
      'Rotta Brasil Express'
    );
    expect(label('ajuda', 'ajuda@clicksign.com', 'Equipe Clicksign')).toBe(
      'Equipe Clicksign'
    );
  });

  it('keeps the name of a person', () => {
    expect(
      senderLabel({ name: 'Fernanda Oviedo', email: 'feovando@meu-chapa.com' })
    ).toBe('Fernanda Oviedo');
    expect(senderLabel({ name: 'oviedo_', email: 'oviedo_@hotmail.com' })).toBe(
      'oviedo_'
    );
    expect(senderLabel()).toBe('Sem nome');
    expect(threadSender({}).name).toBe('Sem nome');
  });

  it('never uses the sender as the title of the e-mail', () => {
    expect(
      threadSubject({
        additional_attributes: { mail_subject: ' Lembrete de vencimento ' },
      })
    ).toBe('Lembrete de vencimento');
    expect(threadSubject({ meta: { sender: { name: 'ajuda' } } })).toBe(
      '(sem assunto)'
    );
  });

  it('says which document a ClickSign e-mail is about', () => {
    expect(
      documentIn(
        'prestes a atingir a data: inventario-MARIA_TESTE_DE_SOUZA.pdf Data limite: 25/12'
      )
    ).toBe('Inventário de Maria Teste de Souza');
    expect(documentIn('<b>contrato-ANA_LIMA.pdf</b> foi finalizado')).toBe(
      'Contrato de Ana Lima'
    );
    expect(documentIn('segue boleto_12.pdf')).toBe('boleto_12.pdf');
    expect(documentIn('veja https://site.com/a/arquivo.pdf')).toBe('');
    expect(documentIn(null)).toBe('');
  });

  it('reads the latest message the list sends with each thread', () => {
    const thread = {
      meta: { sender: { name: 'ajuda', email: 'ajuda@clicksign.com' } },
      messages: [
        {
          message_type: 0,
          content:
            'Documento perto do fim\ncontrato-ANA_LIMA.pdf\nPrazo: 25/12',
          content_attributes: { email: { from_name: 'Equipe Clicksign' } },
        },
      ],
    };
    expect(threadDocument(thread)).toBe('Contrato de Ana Lima');
    expect(threadSnippet(thread)).toContain('Documento perto do fim');
    expect(threadSender(thread).name).toBe('Equipe Clicksign');
  });

  it('drops tracking links and CSS from the preview', () => {
    expect(
      plainSnippet('( http://url.site.io/ls/click?upn=abc ) Pagamento feito')
    ).toBe('Pagamento feito');
    expect(
      plainSnippet('Novas regras 96*{font-family:Arial!important} O que muda')
    ).toBe('Novas regras O que muda');
    expect(plainSnippet('Total de R$ 2.056,91 em 20/12')).toBe(
      'Total de R$ 2.056,91 em 20/12'
    );
  });

  it('uses the name on the e-mail itself inside the thread', () => {
    const conversation = {
      meta: { sender: { name: 'ajuda', email: 'ajuda@clicksign.com' } },
    };
    const email = { from: ['ajuda@clicksign.com'], from_name: 'Clicksign' };
    expect(
      messageFrom(
        { message_type: 0, content_attributes: { email } },
        conversation
      )
    ).toEqual({ name: 'Clicksign', email: 'ajuda@clicksign.com' });
  });
});

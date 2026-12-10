import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { jsPDF as JsPdf } from 'jspdf';
import { parseQuoteText, quoteIssues } from './quoteParser.js';
import {
  buildQuotePdf,
  formatMoney,
  pdfSafe,
  quoteFileName,
  quoteNumber,
} from './quotePdfDocument.js';

const CALCULATOR_QUOTE = `ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS
╭──────────────────────╮
│    IDENTIFICAÇÃO     │
╰──────────────────────╯
👤 CLIENTE: Ana Paula Maccari
╭──────────────────────╮
│  ROTA E ATENDIMENTO  │
╰──────────────────────╯
📍 ORIGEM: Uberaba/MG
📍 DESTINO: Anápolis/GO
🗓️ COLETA: A combinar
🚚 MODALIDADE: Aproveitamento Logístico
╭──────────────────────╮
│    INVESTIMENTO      │
╰──────────────────────╯
💰 OPÇÕES DE INVESTIMENTO
🚚 OPÇÃO 1: TRANSPORTE + SERVIÇOS
(Inclui: Transporte, Ajudantes (4), Montagem/desmontagem (1))
Valor: ✅ R$ 4.061,23

🚚 OPÇÃO 2: SOMENTE TRANSPORTE
(O cliente se responsabiliza por: carga e descarga, montagem dos móveis)
Valor: ✅ R$ 3.211,23
💳 Parcelamos em até 12x no cartão de crédito
╭──────────────────────╮
│      SERVIÇOS        │
╰──────────────────────╯
👷 AJUDANTES: ✅ Incluso | TOTAL: [4] | ORIGEM: [2] | DESTINO: [2]
🛠️ MONTAGEM/DESMONTAGEM: ✅ Incluso | TOTAL: [1] | DESMONTAGEM ORIGEM: [0] | MONTAGEM DESTINO: [1]
╭──────────────────────╮
│      INVENTÁRIO      │
╰──────────────────────╯
• [02] Cama box casal
• [01] Guarda-roupa pequeno 3 portas
• [01] Painel de TV (estante)
• [01] Sofá
• [01] Escrivaninha pequena
• [01] Planta grande
• [01] Ar-condicionado
• [02] Banqueta
• [02] Varais de chão
• [15] Caixas/Sacos grandes
╭──────────────────────╮
│    DADOS OFICIAIS    │
╰──────────────────────╯
🌐 SITE: [www.rottabrasilexpress.com.br](https://www.rottabrasilexpress.com.br)
⚠️ VALIDADE: Uma semana corrida (7 dias)
⚠️ ATENDIMENTO: conforme disponibilidade operacional
⚠️ FORMALIZAÇÃO CONTRATUAL: após aprovação`;

const STOPS_QUOTE = `ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS
👤 CLIENTE: Marcos Vinícius Albuquerque
📍 ORIGEM: Ribeirão Preto/SP
📍 PARADA 1: Uberlândia/MG
📍 PARADA 2: Goiânia/GO
📍 DESTINO: Brasília/DF
🗓️ COLETA: 20 a 22 de janeiro
🚚 OPÇÃO 1: TRANSPORTE + SERVIÇOS
(Inclui: Transporte, Ajudantes (6))
Valor: ✅ R$ 9.450,00
🚚 OPÇÃO 2: SOMENTE TRANSPORTE
(O cliente se responsabiliza por: carga e descarga)
Valor: ✅ R$ 7.980,00
SERVIÇOS
👷 AJUDANTES: ✅ Incluso | TOTAL: [6] | ORIGEM: [3] | DESTINO: [3]
🛠️ MONTAGEM/DESMONTAGEM: ❌ Não contratado
INVENTÁRIO
- 2x Guarda-roupa casal
- Mesa de jantar 6 lugares
- Cadeiras (6)
- Rack - 1
- 25 caixas
⚠️ VALIDADE: 10 dias`;

const TRANSPORT_ONLY_QUOTE = `*ORÇAMENTO ATUALIZADO - ROTTA BRASIL EXPRESS*
👤 *CLIENTE:* JOÃO CARLOS DA SILVA
📍 *ORIGEM: São Paulo/SP*
📍 *DESTINO: Recife/PE*
💰 *OPÇÃO DE INVESTIMENTO*
🚚 *TRANSPORTE*
*Valor:* ✅ *R$ 7.890,00*
INVENTÁRIO
• [01] Geladeira duplex
• [08] Caixas médias`;

const ASSET_DIR = resolve(
  process.cwd(),
  'app/javascript/dashboard/routes/dashboard/quotePdf/assets'
);
const asset = name => new Uint8Array(readFileSync(resolve(ASSET_DIR, name)));
const ASSETS = {
  logo: asset('quote-logo.png'),
  mark: asset('quote-mark.png'),
  icons: {
    whatsapp: asset('quote-icon-whatsapp.png'),
    mail: asset('quote-icon-mail.png'),
    web: asset('quote-icon-web.png'),
    instagram: asset('quote-icon-instagram.png'),
  },
};
const NOW = new Date('2026-12-10T12:00:00-03:00');
const build = text =>
  buildQuotePdf(JsPdf, parseQuoteText(text), ASSETS, {
    now: NOW,
    compress: false,
  });

// 100 linhas no bloco SERVIÇOS, nos formatos que aparecem nos orçamentos:
// incluso, com valor, com origem/destino, só o nome e não contratado.
const MANY_SERVICES = Array.from({ length: 100 }, (_, index) => {
  const name = `Serviço extra ${index + 1}`;
  return [
    `• ${name}: ✅ Incluso`,
    `• ${name}: R$ ${100 + index},50`,
    `• ${name}: ✅ Incluso | ORIGEM: [1] | DESTINO: [2]`,
    `- ${name}`,
    `• ${name}: ❌ Não contratado`,
  ][index % 5];
}).join('\n');

const withServices = (quote, services) =>
  quote.replace(/👷 AJUDANTES[^\n]*\n🛠️ MONTAGEM[^\n]*/, services);

const withStops = (quote, count) =>
  quote.replace(
    '📍 DESTINO:',
    `${Array.from(
      { length: count },
      (_, index) => `📍 PARADA ${index + 1}: Cidade ${index + 1}/MG`
    ).join('\n')}\n📍 DESTINO:`
  );

// Menor altura (em pt, a partir do pé da folha) em que o PDF escreve texto.
// Abaixo de zero o texto saiu da página.
const lowestText = output =>
  Math.min(
    ...[...output.matchAll(/(-?[\d.]+) (-?[\d.]+) Td/g)].map(match =>
      Number(match[2])
    )
  );

describe('parseQuoteText', () => {
  it('reads the calculator quote the team sends on WhatsApp', () => {
    const data = parseQuoteText(CALCULATOR_QUOTE);

    expect(data.client).toBe('Ana Paula Maccari');
    expect(data.route.map(point => [point.label, point.value])).toEqual([
      ['Origem', 'Uberaba/MG'],
      ['Destino', 'Anápolis/GO'],
    ]);
    expect(data.collection).toBe('A combinar');
    expect(data.options.map(option => option.value)).toEqual([
      4061.23, 3211.23,
    ]);
    expect(data.installments).toEqual({ count: 12 });
    expect(data.services.map(service => service.name)).toEqual([
      'Ajudantes',
      'Montagem/desmontagem',
    ]);
    expect(data.items).toHaveLength(10);
    expect(data.items.reduce((sum, item) => sum + item.qty, 0)).toBe(27);
    expect(quoteIssues(data)).toEqual([]);
  });

  it('keeps stops in order and drops services that were not hired', () => {
    const data = parseQuoteText(STOPS_QUOTE);

    expect(data.route.map(point => point.label)).toEqual([
      'Origem',
      'Parada 1',
      'Parada 2',
      'Destino',
    ]);
    expect(
      data.services.filter(service => service.included).map(s => s.name)
    ).toEqual(['Ajudantes']);
    expect(data.items.map(item => [item.qty, item.name])).toEqual([
      [2, 'Guarda-roupa casal'],
      [1, 'Mesa de jantar 6 lugares'],
      [6, 'Cadeiras'],
      [1, 'Rack'],
      [25, 'Caixas'],
    ]);
  });

  it('reads a single transport-only option written in bold', () => {
    const data = parseQuoteText(TRANSPORT_ONLY_QUOTE);

    expect(data.updated).toBe(true);
    expect(data.client).toBe('João Carlos da Silva');
    expect(data.options).toHaveLength(1);
    expect(data.options[0].value).toBe(7890);
    expect(data.services).toEqual([]);
  });

  it('reads every line of a long services block with its own name', () => {
    const data = parseQuoteText(withServices(CALCULATOR_QUOTE, MANY_SERVICES));
    const included = data.services.filter(service => service.included);

    expect(data.unread).toEqual([]);
    expect(data.services).toHaveLength(100);
    expect(included).toHaveLength(80);
    expect(included[1]).toMatchObject({
      name: 'Serviço extra 2',
      amount: 101.5,
    });
    expect(included[2]).toMatchObject({
      name: 'Serviço extra 3',
      origin: { qty: 1 },
      destination: { qty: 2 },
      total: 3,
    });
    expect(included[3].name).toBe('Serviço extra 4');
  });

  it('keeps standard and custom services apart', () => {
    const data = parseQuoteText(`Cliente: Fernanda Lima
Rota: Campinas/SP → Curitiba/PR
Valor: R$ 5.230,50
Serviços considerados:
- Ajudantes na origem: 2
- Montagem no destino: 1
- Material e embalagem: R$ 180,00
- Embalagem de louças: R$ 90,00
- Içamento de geladeira: R$ 250,00
- Instalação de ar-condicionado: 1
- Limpeza pós-mudança: não contratado`);

    expect(data.services.map(service => service.name)).toEqual([
      'Ajudantes',
      'Montagem/desmontagem',
      'Material e embalagem',
      'Embalagem de louças',
      'Içamento de geladeira',
      'Instalação de ar-condicionado',
      'Limpeza pós-mudança',
    ]);
    expect(data.services[5].total).toBe(1);
    expect(data.services[6].included).toBe(false);
    expect(data.unread).toEqual([]);
  });

  it('flags what blocks the PDF when the text is loose', () => {
    const data = parseQuoteText('mudança da dona Cida, uns 20 itens');

    expect(
      quoteIssues(data)
        .filter(issue => issue.blocking)
        .map(issue => issue.field)
    ).toEqual(['client', 'route', 'value']);
  });
});

describe('buildQuotePdf', () => {
  it('fits a regular quote on one page with the company data', () => {
    const result = build(CALCULATOR_QUOTE);
    const output = result.doc.output();

    expect(result.pages).toBe(1);
    expect(result.fileName).toBe('Orcamento-Rotta-Ana-Paula-Maccari.pdf');
    expect(result.number).toMatch(/^RBX-[A-Z2-9]{8}$/);
    expect(result.validUntil).toBe('17/12/2026');
    expect(output).toContain('CNPJ 65.645.298/0001-32');
    expect(output).toContain('R$ 4.061,23');
  });

  it('adds pages for a long inventory and numbers them', () => {
    const items = Array.from(
      { length: 60 },
      (_, index) => `• [01] Item número ${index + 1}`
    ).join('\n');
    const result = build(
      CALCULATOR_QUOTE.replace(/• \[02\] Cama box casal[\s\S]*?grandes/, items)
    );
    const output = result.doc.output();

    expect(result.pages).toBeGreaterThan(1);
    expect(output).toContain(`Página ${result.pages} de ${result.pages}`);
    expect(output).toContain('Item número 60');
  });

  it('spreads 100 services and 12 stops over pages without leaving the page', () => {
    const result = build(
      withStops(
        withServices(CALCULATOR_QUOTE, MANY_SERVICES).replace(
          '(Inclui: Transporte, Ajudantes (4), Montagem/desmontagem (1))\n',
          ''
        ),
        12
      )
    );
    const output = result.doc.output();

    expect(result.pages).toBeGreaterThan(2);
    expect(output).toContain('CONTINUAÇÃO');
    expect(output).toContain('Serviço extra 99');
    expect(output).toContain('Cidade 12/MG');
    expect(output).toContain(
      'Inclui transporte e os 80 serviços listados abaixo'
    );
    expect(lowestText(output)).toBeGreaterThan(0);
  });

  it('moves long notes to the next page instead of cutting them', () => {
    const notes = Array.from(
      { length: 60 },
      (_, index) => `⚠️ OBSERVAÇÃO: Condição combinada número ${index + 1}.`
    ).join('\n');
    const result = build(`${CALCULATOR_QUOTE}\n${notes}`);
    const output = result.doc.output();

    expect(result.pages).toBeGreaterThan(1);
    expect(output).toContain('combinada número 60.');
    expect(lowestText(output)).toBeGreaterThan(0);
  });

  it('gives the same number to the same quote', () => {
    const data = parseQuoteText(CALCULATOR_QUOTE);
    expect(quoteNumber(data)).toBe(
      quoteNumber(parseQuoteText(CALCULATOR_QUOTE))
    );
    expect(quoteFileName({ client: 'José D’Ávila' })).toBe(
      'Orcamento-Rotta-Jose-D-Avila.pdf'
    );
  });
});

describe('text helpers', () => {
  it('formats money in Brazilian reais', () => {
    expect(formatMoney(28640.9)).toBe('R$ 28.640,90');
    expect(formatMoney(180)).toBe('R$ 180,00');
  });

  it('keeps only characters the PDF font can draw', () => {
    expect(pdfSafe('Uberaba → Anápolis 🚚')).toBe('Uberaba - Anápolis');
  });
});

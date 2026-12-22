// Icon for an item of the moving list, by the first piece of furniture its
// name mentions ("Mesa com 6 cadeiras" is a table). What comes in parentheses
// is what goes inside the box, so it does not count.
const ICONS = [
  [/caixas?|caixotes?|engradados?/, 'i-lucide-package'],
  [
    /geladeiras?|refrigerador(es)?|freezers?|frigobar(es)?/,
    'i-lucide-refrigerator',
  ],
  [
    /maquinas? de lavar|lavadoras?|lava e seca|secadoras?|tanquinhos?/,
    'i-lucide-washing-machine',
  ],
  [/fogao|fogoes|cooktops?|fornos?|coifas?/, 'i-lucide-cooking-pot'],
  [/micro-?\s?ondas/, 'i-lucide-microwave'],
  [/sofas?|chaise/, 'i-lucide-sofa'],
  [/camas?|colchao|colchoes|box|cabeceiras?|beliches?/, 'i-lucide-bed-double'],
  [/bercos?|carrinhos? de bebe/, 'i-lucide-baby'],
  [
    /poltronas?|cadeiras?|banquetas?|bancos?|puffs?|pufes?/,
    'i-lucide-armchair',
  ],
  [
    /guarda-?\s?roupas?|roupeiros?|araras?|closets?|malas? de roupa/,
    'i-lucide-shirt',
  ],
  [
    /estantes?|livreiros?|livros?|racks?|paine(l|is)|prateleiras?/,
    'i-lucide-library',
  ],
  [
    /comodas?|gaveteiros?|criados?-?\s?mudos?|buffets?|aparador(es)?|armarios?|cristaleiras?/,
    'i-lucide-rows-3',
  ],
  [/mesas?|mesinhas?|escrivaninhas?|bancadas?/, 'i-lucide-table-2'],
  [/tvs?|televis(ao|ores|oes)/, 'i-lucide-tv'],
  [
    /computador(es)?|monitor(es)?|cpu|notebooks?|impressoras?/,
    'i-lucide-monitor',
  ],
  [/quadros?|espelhos?|telas?|molduras?/, 'i-lucide-image'],
  [/abajur(es)?|luminarias?|lustres?/, 'i-lucide-lamp'],
  [/ar-?\s?condicionado|climatizador(es)?/, 'i-lucide-air-vent'],
  [/ventilador(es)?/, 'i-lucide-fan'],
  [/bicicletas?|bikes?/, 'i-lucide-bike'],
  [/motos?|motocicletas?/, 'i-lucide-motorbike'],
  [/esteiras?|halter(es)?|bicicleta ergometrica|academia/, 'i-lucide-dumbbell'],
  [/vasos?|plantas?/, 'i-lucide-flower-2'],
  [/malas?|mochilas?|bolsas?|sacolas?|sacos?/, 'i-lucide-luggage'],
  [/pianos?|teclados?/, 'i-lucide-piano'],
  [/violao|violoes|guitarras?/, 'i-lucide-guitar'],
  [/brinquedos?/, 'i-lucide-toy-brick'],
  [/adegas?/, 'i-lucide-wine'],
].map(([words, icon]) => [
  new RegExp(`(^|[^a-z])(${words.source})(?![a-z])`),
  icon,
]);

const DEFAULT_ICON = 'i-lucide-box';

export const itemHead = name =>
  String(name || '')
    .split('(')[0]
    .trim() || String(name || '').trim();

export const inventoryItemIcon = name => {
  const text = itemHead(name)
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '');
  return ICONS.reduce(
    (best, [pattern, icon]) => {
      const at = text.search(pattern);
      return at >= 0 && at < best.at ? { at, icon } : best;
    },
    { at: Infinity, icon: DEFAULT_ICON }
  ).icon;
};

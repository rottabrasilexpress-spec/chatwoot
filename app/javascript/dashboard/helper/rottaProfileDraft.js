// The move profile form: which fields the person changed, and what is sent.
export const PROFILE_KEY = 'rotta_move_profile';
// Tells the server which fields were typed: they stay until the conversation
// brings something newer (Rotta::TypedProfile).
export const TYPED_NOW_KEY = 'rotta_profile_typed_now';

export const PROFILE_LABELS = {
  budget_value: 'Valor do transporte',
  driver_value: 'Valor do motorista',
  driver_value_helpers: 'Valor do motorista com ajudantes',
  origin: 'Cidade da coleta',
  origin_address: 'Endereço de coleta',
  destination: 'Cidade da entrega',
  destination_address: 'Endereço de entrega',
  move_date: 'Data da mudança',
  collection_window: 'Janela de coleta',
  items: 'Lista de itens',
  helpers_origin: 'Ajudantes na coleta',
  helpers_destination: 'Ajudantes na entrega',
  disassembly_items: 'Desmontagem',
  assembly_items: 'Montagem',
  observations: 'Observações',
};

const asText = value => String(value ?? '').trim();

export const changedProfileFields = (before, after) =>
  Object.fromEntries(
    Object.entries(after || {}).filter(
      ([key, value]) => asText(value) !== asText(before?.[key])
    )
  );

export const profileUpdate = (saved, changed) => ({
  [PROFILE_KEY]: { ...saved, ...changed },
  [TYPED_NOW_KEY]: Object.keys(changed),
});

// One line per changed field, for the question before discarding.
export const draftSummary = (changed, limit = 90) =>
  Object.entries(changed || {}).map(([key, value]) => {
    const text = asText(value).replace(/\s*\n+\s*/g, ', ');
    return {
      key,
      label: PROFILE_LABELS[key] || key,
      value: text.length > limit ? `${text.slice(0, limit).trimEnd()}…` : text,
    };
  });

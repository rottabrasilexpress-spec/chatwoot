// A client who left the archive by writing again and was put in Caio Atenção.
// The backend records it in additional_attributes.rotta_caio_attention when it
// applies the label (Rotta::AutomaticLabels::CaioDecision#archived_outcome).
// It is shown only while the conversation is still in Caio Atenção.

export const canonicalLabel = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/^\[\d+\]\s*/, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '')
    .replace(/^\d+-/, '');

export const hasCaioLabel = labels =>
  (labels || []).some(label => canonicalLabel(label) === 'caio-atencao');

export const archiveRecovery = conversation => {
  const info = conversation?.additional_attributes?.rotta_caio_attention;
  if (info?.recovered_from_archive !== true) return null;
  if (!hasCaioLabel(conversation.labels)) return null;

  return {
    archivedAt: info.archived_at || null,
    recoveredAt: info.applied_at || null,
  };
};

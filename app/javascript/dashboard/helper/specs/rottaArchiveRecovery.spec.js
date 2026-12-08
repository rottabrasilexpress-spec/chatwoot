import {
  archiveRecovery,
  canonicalLabel,
  hasCaioLabel,
} from '../rottaArchiveRecovery';

const recovered = (labels, attention) => ({
  labels,
  additional_attributes: { rotta_caio_attention: attention },
});

const RECOVERED_INFO = {
  recovered_from_archive: true,
  archived_at: '2026-12-01T12:00:00Z',
  applied_at: '2026-12-08T17:26:00Z',
};

describe('rottaArchiveRecovery', () => {
  it('normalizes Caio Atenção label titles the way the label list shows them', () => {
    expect(canonicalLabel('caio-atencao')).toBe('caio-atencao');
    expect(canonicalLabel('Caio Atenção')).toBe('caio-atencao');
    expect(canonicalLabel('[3] Caio Atenção')).toBe('caio-atencao');
    expect(canonicalLabel('3-caio-atencao')).toBe('caio-atencao');
  });

  it('finds the Caio label among the conversation labels', () => {
    expect(hasCaioLabel(['kelvin', 'caio-atencao'])).toBe(true);
    expect(hasCaioLabel(['kelvin', 'kelvin-caio'])).toBe(false);
    expect(hasCaioLabel(undefined)).toBe(false);
  });

  it('returns the archive and recovery dates for a recovered conversation in Caio', () => {
    expect(
      archiveRecovery(recovered(['caio-atencao'], RECOVERED_INFO))
    ).toEqual({
      archivedAt: '2026-12-01T12:00:00Z',
      recoveredAt: '2026-12-08T17:26:00Z',
    });
  });

  it('ignores conversations that went to Caio for another reason', () => {
    expect(
      archiveRecovery(
        recovered(['caio-atencao'], {
          ...RECOVERED_INFO,
          recovered_from_archive: false,
        })
      )
    ).toBeNull();
    expect(archiveRecovery(recovered(['caio-atencao'], null))).toBeNull();
    expect(archiveRecovery({ labels: ['caio-atencao'] })).toBeNull();
    expect(archiveRecovery(undefined)).toBeNull();
  });

  it('hides the mark once the conversation left Caio Atenção', () => {
    expect(archiveRecovery(recovered(['kelvin'], RECOVERED_INFO))).toBeNull();
    expect(archiveRecovery(recovered([], RECOVERED_INFO))).toBeNull();
  });

  it('keeps the mark when the backend did not record the dates', () => {
    expect(
      archiveRecovery(
        recovered(['caio-atencao'], { recovered_from_archive: true })
      )
    ).toEqual({ archivedAt: null, recoveredAt: null });
  });
});

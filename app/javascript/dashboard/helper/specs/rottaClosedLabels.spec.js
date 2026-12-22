import { notifyClosedLabels } from '../rottaClosedLabels';
import {
  dismissLabelToast,
  holdLabelToast,
  labelToasts,
  releaseLabelToast,
  showLabelToast,
} from '../rottaLabelToast';

const change = {
  contact_name: 'Marina',
  reason: 'sent',
  added: ['clientes-fechados'],
  removed: ['orcamento-feito', 'vip'],
  kept: ['caio-atencao'],
};

describe('aviso das etiquetas trocadas pelo contrato', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    [...labelToasts.items].forEach(item => dismissLabelToast(item.id));
  });
  afterEach(() => {
    vi.restoreAllMocks();
    vi.useRealTimers();
  });

  it('usa o nome e a cor de cada etiqueta', () => {
    notifyClosedLabels(change, [{ title: 'vip', color: '#123456' }]);
    expect(labelToasts.items).toHaveLength(1);
    expect(labelToasts.items[0]).toMatchObject({
      action: 'swap',
      contactName: 'Marina',
      added: [{ title: 'Clientes fechados 🤝', color: '#059669' }],
      kept: [{ title: 'Caio Atenção' }],
    });
    expect(labelToasts.items[0].removed[1].color).toBe('#123456');
  });

  it('não aparece quando nada mudou ou o servidor não respondeu', () => {
    expect(notifyClosedLabels(null)).toBeNull();
    expect(notifyClosedLabels({ added: [], removed: [] })).toBeNull();
    expect(labelToasts.items).toHaveLength(0);
  });

  it('some sozinho, mas espera enquanto o mouse está em cima', () => {
    const id = notifyClosedLabels(change);
    vi.advanceTimersByTime(7900);
    expect(labelToasts.items).toHaveLength(1);
    holdLabelToast(id);
    vi.advanceTimersByTime(20000);
    expect(labelToasts.items).toHaveLength(1);
    releaseLabelToast(id);
    vi.advanceTimersByTime(8000);
    expect(labelToasts.items).toHaveLength(0);
  });

  it('conta o tempo só depois que a pessoa volta para o chat', () => {
    const hidden = vi.spyOn(document, 'hidden', 'get').mockReturnValue(true);
    notifyClosedLabels(change);
    vi.advanceTimersByTime(60000);
    expect(labelToasts.items).toHaveLength(1);
    hidden.mockReturnValue(false);
    document.dispatchEvent(new Event('visibilitychange'));
    vi.advanceTimersByTime(8000);
    expect(labelToasts.items).toHaveLength(0);
  });

  it('mantém o aviso de uma etiqueta só', () => {
    showLabelToast({ action: 'added', title: 'VIP', color: '#fff' });
    expect(labelToasts.items[0]).toMatchObject({ action: 'added' });
    vi.advanceTimersByTime(3200);
    expect(labelToasts.items).toHaveLength(0);
  });
});

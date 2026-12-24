import { recentErrors, startErrorTrail } from '../errorTrail';
import {
  MAX_FILES,
  clearDraft,
  closeReport,
  draft,
  fileProblem,
  fileSize,
  keepDraft,
  openReport,
  reportContext,
  reportWindow,
  statusOf,
} from '../rottaReport';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const file = (type, size = 1000, name = 'arquivo') => ({ type, size, name });

describe('rottaReport', () => {
  beforeEach(() => {
    clearDraft();
    closeReport();
  });

  it('takes photos, videos and PDF up to 50 MB', () => {
    expect(fileProblem(file('image/png'), 0)).toBe('');
    expect(fileProblem(file('video/quicktime', 50 * 1024 * 1024), 3)).toBe('');
    expect(fileProblem(file('application/pdf'), 0)).toBe('');
    expect(fileProblem(file('application/zip'), 0)).toContain('não é foto');
    expect(fileProblem(file('', 10), 0)).toContain('não é foto');
    expect(fileProblem(file('video/mp4', 51 * 1024 * 1024), 0)).toContain(
      '50 MB'
    );
    expect(fileProblem(file('image/png'), MAX_FILES)).toContain('até 10');
    expect(fileSize(300)).toBe('1 KB');
    expect(fileSize(2.5 * 1024 * 1024)).toBe('2,5 MB');
  });

  it('keeps what was written and forgets it once sent', () => {
    Object.assign(draft, { kind: 'idea', message: 'Um som novo' });
    keepDraft();
    expect(JSON.parse(localStorage.getItem('rotta_report_draft'))).toEqual({
      kind: 'idea',
      message: 'Um som novo',
    });
    clearDraft();
    expect(draft).toMatchObject({ kind: 'problem', message: '', files: [] });
  });

  it('remembers the page where it was opened and the last errors', () => {
    startErrorTrail();
    window.history.pushState({}, '', '/app/accounts/1/conversations/77');
    openReport();
    window.dispatchEvent(
      new ErrorEvent('error', { message: 'x is null', filename: '/a/b.js' })
    );
    window.history.pushState({}, '', '/app/accounts/1/calendario');
    // Opening again, from the menu, is still the same report.
    openReport();
    const { page, conversation_id: id, errors } = reportContext();
    expect(page).toBe(
      '/app/accounts/1/conversations/77 > /app/accounts/1/calendario'
    );
    expect(id).toBe('77');
    expect(errors).toEqual(recentErrors());
    expect(errors[errors.length - 1]).toContain('x is null (b.js:');
    expect(reportWindow.open).toBe(true);
  });

  it('never shows an unknown status', () => {
    expect(statusOf('guided').name).toBe('Respondido');
    expect(statusOf('outra').name).toBe('Recebido');
  });
});

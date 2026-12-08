import { defineComponent, h } from 'vue';
import { mount } from '@vue/test-utils';
import TasksAPI from 'dashboard/api/captain/tasks';
import {
  SPELLING_DELAY_MS,
  isSafeCorrection,
  keepEdges,
  useRottaAutoSpelling,
  worthChecking,
} from '../useRottaAutoSpelling';

vi.mock('dashboard/api/captain/tasks', () => ({
  default: { rewrite: vi.fn() },
}));

const mountSpelling = (initial, { enabled = true } = {}) => {
  const state = { message: initial, enabled };
  let spelling;
  mount(
    defineComponent({
      setup() {
        spelling = useRottaAutoSpelling({
          getMessage: () => state.message,
          setMessage: text => {
            state.message = text;
          },
          isEnabled: () => state.enabled,
          getConversationId: () => 5440,
        });
        return () => h('div');
      },
    })
  );
  return { state, spelling };
};

describe('useRottaAutoSpelling', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    TasksAPI.rewrite.mockReset();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  describe('isSafeCorrection', () => {
    it('accepts spelling and accent fixes', () => {
      expect(
        isSafeCorrection(
          'voce consegue fazer a mudansa amanha?',
          'você consegue fazer a mudança amanhã?'
        )
      ).toBe(true);
    });

    it('rejects a correction that touches values or dates', () => {
      expect(
        isSafeCorrection('fica R$ 1.500 no dia 17', 'fica R$ 1.600 no dia 17')
      ).toBe(false);
    });

    it('rejects a rewrite instead of a spelling fix', () => {
      expect(
        isSafeCorrection(
          'blz, te mando o valor ja ja',
          'Combinado, em instantes envio o orçamento para você.'
        )
      ).toBe(false);
      expect(isSafeCorrection('oi tudo bem', 'olá como vai')).toBe(false);
    });

    it('rejects changes to links, formatting or line breaks', () => {
      expect(isSafeCorrection('veja www.rotta.com', 'veja www.rota.com')).toBe(
        false
      );
      expect(isSafeCorrection('*valor* certo', 'valor certo')).toBe(false);
      expect(isSafeCorrection('oi\nvoce', 'oi você')).toBe(false);
    });
  });

  it('keeps the trailing space the agent is typing after', () => {
    expect(keepEdges('voce ', 'você')).toBe('você ');
  });

  it('skips canned responses, mentions and very short text', () => {
    expect(worthChecking('/orcamento')).toBe(false);
    expect(worthChecking('fala com @kel')).toBe(false);
    expect(worthChecking('ok')).toBe(false);
    expect(worthChecking('voce viu?')).toBe(true);
  });

  it('applies the fix after the agent stops typing', async () => {
    TasksAPI.rewrite.mockResolvedValue({
      data: { message: 'você consegue amanhã?' },
    });
    const { state, spelling } = mountSpelling('voce consegue amanha? ');

    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS);

    expect(TasksAPI.rewrite).toHaveBeenCalledWith(
      {
        content: 'voce consegue amanha? ',
        operation: 'fix_spelling_pt_br',
        conversationId: 5440,
      },
      expect.any(AbortSignal)
    );
    expect(state.message).toBe('você consegue amanhã? ');
  });

  it('does not overwrite text the agent kept typing', async () => {
    let resolve;
    TasksAPI.rewrite.mockReturnValue(
      new Promise(done => {
        resolve = done;
      })
    );
    const { state, spelling } = mountSpelling('voce viu');

    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS);
    state.message = 'voce viu o valor';
    resolve({ data: { message: 'você viu' } });
    await vi.runAllTimersAsync();

    expect(state.message).toBe('voce viu o valor');
  });

  it('waits for a pause and checks only the last text', async () => {
    TasksAPI.rewrite.mockResolvedValue({ data: { message: 'não sei' } });
    const { state, spelling } = mountSpelling('nao');

    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS / 2);
    state.message = 'nao sei';
    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS);

    expect(TasksAPI.rewrite).toHaveBeenCalledTimes(1);
    expect(state.message).toBe('não sei');
  });

  it('does nothing on private notes', async () => {
    const { spelling } = mountSpelling('voce viu', { enabled: false });

    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS);

    expect(TasksAPI.rewrite).not.toHaveBeenCalled();
  });

  it('leaves the text alone when the check fails', async () => {
    TasksAPI.rewrite.mockRejectedValue(new Error('offline'));
    const { state, spelling } = mountSpelling('voce viu');

    spelling.schedule();
    await vi.advanceTimersByTimeAsync(SPELLING_DELAY_MS);

    expect(state.message).toBe('voce viu');
  });
});

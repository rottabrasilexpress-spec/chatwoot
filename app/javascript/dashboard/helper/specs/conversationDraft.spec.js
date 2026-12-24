import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { draftInConversation } from '../conversationDraft';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('shared/helpers/clipboard', () => ({
  copyTextToClipboard: vi.fn(async () => {}),
}));

const setup = ({ open = null, draft = '' } = {}) => {
  const dispatch = vi.fn(async () => {});
  const push = vi.fn(async () => {});
  return {
    dispatch,
    push,
    tools: {
      store: {
        getters: {
          getCurrentAccountId: 1,
          getSelectedChat: { id: open },
          'draftMessages/get': () => draft,
        },
        dispatch,
      },
      router: {
        currentRoute: { value: { params: { conversation_id: `${open}` } } },
        push,
      },
    },
  };
};
const target = { conversationId: 8048, text: 'Oi, Luiza!' };

describe('draftInConversation', () => {
  it('leaves the text as a draft and opens the conversation', async () => {
    const { tools, dispatch, push } = setup({ open: 12 });
    expect(await draftInConversation(tools, target)).toBe(true);
    expect(dispatch).toHaveBeenCalledWith('draftMessages/set', {
      key: 'draft-8048-REPLY',
      message: 'Oi, Luiza!',
    });
    expect(push.mock.calls[0][0]).toContain('accounts/1/conversations/8048');
  });

  it('never writes over a message somebody has begun', async () => {
    const { tools, dispatch, push } = setup({ draft: 'Bom dia, segue o' });
    expect(await draftInConversation(tools, target)).toBe(false);
    expect(dispatch).not.toHaveBeenCalled();
    expect(push).toHaveBeenCalled();
  });

  it('uses the field on screen when the conversation is open', async () => {
    const { tools, push } = setup({ open: 8048 });
    const insert = vi.fn(({ onInserted }) => onInserted());
    emitter.on(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, insert);
    expect(await draftInConversation(tools, target)).toBe(true);
    emitter.off(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, insert);
    expect(insert.mock.calls[0][0].text).toBe('Oi, Luiza!');
    expect(push).not.toHaveBeenCalled();
  });
});

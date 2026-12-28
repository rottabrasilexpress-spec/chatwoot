import { clientPaper, contractPending } from '../clientPaper';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const contactWith = state => ({
  id: 1,
  custom_attributes: {
    rotta_hub: {
      linked: true,
      freights: [{ id: 'a', status: 'active', docs: { contract: { state } } }],
    },
  },
});
const chat = {
  additional_attributes: {
    rotta_client_paper: { message_ids: [3, 4], kind: 'rg' },
  },
};

describe('clientPaper', () => {
  it('shows the document while the contract was not made', () => {
    expect(clientPaper(chat, { id: 1 })).toEqual({
      messageIds: [3, 4],
      name: 'o RG',
    });
    expect(clientPaper(chat, contactWith('missing'))).not.toBeNull();
    expect(clientPaper({}, { id: 1 })).toBeNull();
  });

  it('leaves once the contract is out', () => {
    expect(clientPaper(chat, contactWith('sent'))).toBeNull();
    expect(contractPending(contactWith('signed'))).toBe(false);
    expect(contractPending(contactWith('canceled'))).toBe(true);
  });
});

import { isEmailConversation } from '../emailConversation';

describe('isEmailConversation', () => {
  it('spots e-mails from the list API and from the realtime event', () => {
    expect(isEmailConversation({ meta: { channel: 'Channel::Email' } })).toBe(
      true
    );
    expect(
      isEmailConversation({ channel: 'Channel::Email', meta: { sender: {} } })
    ).toBe(true);
  });

  it('keeps WhatsApp and unknown conversations', () => {
    expect(isEmailConversation({ meta: { channel: 'Channel::Api' } })).toBe(
      false
    );
    expect(isEmailConversation({ channel: 'Channel::Whatsapp' })).toBe(false);
    expect(isEmailConversation({})).toBe(false);
    expect(isEmailConversation(null)).toBe(false);
  });
});

// Rotta: e-mails are read only in the Gmail tab. The channel comes in
// meta.channel from the list API and at the top level (channel) from the
// realtime "conversation.created" event, so check both.
export const isEmailConversation = conversation =>
  (conversation?.meta?.channel || conversation?.channel) === 'Channel::Email';

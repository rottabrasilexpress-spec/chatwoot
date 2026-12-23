import {
  MAX_DATE_NOTICES,
  dateNotices,
  dismissDateNotice,
  pushDateNotice,
} from '../useRottaDateNotices';

const change = (id, kind = 'pickup') => ({ id, kind, to: '2027-01-09' });
const data = (conversation, changes) => ({
  account_id: 1,
  conversation_id: conversation,
  contact_name: ' Marina ',
  changes,
});

describe('useRottaDateNotices', () => {
  beforeEach(() => {
    dateNotices.value = [];
  });

  it('keeps one card per client, the newest first', () => {
    pushDateNotice(data(1, [change('a')]));
    pushDateNotice(data(2, [change('b')]));
    pushDateNotice(data(1, [change('c'), change('d', 'delivery')]));
    expect(dateNotices.value.map(({ key }) => key)).toEqual(['1-c', '2-b']);
    expect(dateNotices.value[0].name).toBe('Marina');
    expect(dateNotices.value[0].changes).toHaveLength(2);
    dismissDateNotice('1-c');
    expect(dateNotices.value.map(({ id }) => id)).toEqual([2]);
  });

  it('ignores what has no change and limits the pile', () => {
    pushDateNotice(data(1, []));
    pushDateNotice(data(null, [change('a')]));
    pushDateNotice(null);
    expect(dateNotices.value).toEqual([]);
    Array.from({ length: 9 }, (_, index) =>
      pushDateNotice(data(index + 1, [change(`x${index}`)]))
    );
    expect(dateNotices.value).toHaveLength(MAX_DATE_NOTICES);
  });
});

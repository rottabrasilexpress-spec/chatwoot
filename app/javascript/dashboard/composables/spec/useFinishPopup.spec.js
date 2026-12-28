import { nextTick, ref } from 'vue';
import { useFinishPopup } from '../useFinishPopup';

const row = (id, paidOn, extra = {}) => ({
  id,
  finish: { paid: true, paid_on: paidOn, ...extra },
});
const today = ref('2026-12-28');

describe('useFinishPopup', () => {
  beforeEach(() => window.localStorage.clear());

  it('opens for who has just paid, once in this browser', async () => {
    const rows = ref([row(1, '2026-12-10'), row(2, '2026-12-28')]);
    const popup = useFinishPopup(rows, today, ref(true));
    expect(popup.row.value.id).toBe(2);
    popup.close();
    rows.value = [...rows.value];
    await nextTick();
    expect(popup.row.value).toBe(null);
    expect(useFinishPopup(rows, today, ref(true)).row.value).toBe(null);
  });

  it('opens for a move that arrives with an older day typed', async () => {
    const rows = ref([row(1, '2026-12-10')]);
    const popup = useFinishPopup(rows, today, ref(true));
    expect(popup.row.value).toBe(null);
    rows.value = [...rows.value, row(3, '2026-12-20')];
    await nextTick();
    expect(popup.row.value.id).toBe(3);
  });

  it('does not take the first answer of the server for news', async () => {
    const rows = ref([]);
    const loaded = ref(false);
    const popup = useFinishPopup(rows, today, loaded);
    rows.value = [row(1, '2026-12-10')];
    loaded.value = true;
    await nextTick();
    expect(popup.row.value).toBe(null);
  });

  it('closes when the row leaves and never opens with something to receive', async () => {
    const rows = ref([row(4, '2026-12-28')]);
    const popup = useFinishPopup(rows, today, ref(true));
    rows.value = [row(5, null, { paid: false })];
    await nextTick();
    expect(popup.row.value).toBe(null);
  });
});

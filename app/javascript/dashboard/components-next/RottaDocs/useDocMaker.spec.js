import { effectScope, nextTick, ref } from 'vue';
import { flushPromises } from '@vue/test-utils';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { docMaker } from 'dashboard/helper/docMaker';
import { useDocMaker } from './useDocMaker';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { documents: vi.fn(), paymentJob: vi.fn() },
}));

const hub = {
  name: 'Marina Teste',
  freightValue: 'R$ 6.000,00',
  helpersOrigin: 2,
  helpersDestination: 2,
  disassemblyItems: '• Guarda-roupa',
  assemblyItems: '',
  assemblyDestination: 1,
};
const client = (profile, typed, state = 'missing') => ({
  id: 7,
  custom_attributes: {
    rotta_move_profile: profile,
    rotta_profile_typed: typed,
    rotta_hub: {
      linked: true,
      hub_url: 'https://hub.test',
      freights: [{ id: 'f1', status: 'active', docs: { contract: { state } } }],
    },
  },
});
const T = '2026-12-28T21:00:00Z';
let scope;
const open = async (contact, type = 'contract') => {
  RottaHubAPI.documents.mockImplementation(async (id, body) =>
    body.op === 'review'
      ? {
          data: {
            review: { form: hub, blockers: [], warnings: [], files: [] },
          },
        }
      : { data: { job_id: body } }
  );
  RottaHubAPI.paymentJob.mockImplementation(async body => ({
    data: { status: 'failed', error: 'fim', body },
  }));
  Object.assign(docMaker, {
    open: true,
    type,
    contactId: 7,
    freightId: 'f1',
    messageId: null,
    conversationId: null,
    sameMove: true,
  });
  scope = effectScope();
  const maker = scope.run(() => useDocMaker({ contact }));
  await flushPromises();
  return maker;
};
const saved = () =>
  RottaHubAPI.documents.mock.calls.find(([, body]) => body.op === 'save')?.[1]
    .values;

describe('useDocMaker and the move profile', () => {
  afterEach(() => scope.stop());

  it('opens with what the team typed in the profile and sends it to the hub', async () => {
    const maker = await open(
      ref(
        client(
          {
            budget_value: 'R$ 5.200,00',
            helpers_origin: 0,
            disassembly_items: 'Não precisa',
          },
          { budget_value: T, helpers_origin: T, disassembly_items: T }
        )
      )
    );
    expect(maker.form).toMatchObject({
      freightValue: 'R$ 5.200,00',
      helpersOrigin: 0,
      helpersDestination: 2,
      disassemblyItems: '',
    });
    await maker.draw();
    expect(saved()).toEqual({
      freightValue: 'R$ 5.200,00',
      helpersOrigin: 0,
      disassemblyItems: '',
      disassemblyOrigin: 0,
    });
  });

  it('follows the profile while open, except what was changed here', async () => {
    const contact = ref(client({ budget_value: 'R$ 6.000,00' }, {}));
    const maker = await open(contact);
    maker.edit('helpersOrigin', 1);
    contact.value = client(
      { budget_value: 'R$ 5.500,00', helpers_origin: 4 },
      { budget_value: T, helpers_origin: T }
    );
    await nextTick();
    expect(maker.form).toMatchObject({
      freightValue: 'R$ 5.500,00',
      helpersOrigin: 1,
    });
  });

  it('takes out a service the hub has without any furniture', async () => {
    const maker = await open(ref(client({}, {})));
    maker.edit('assemblyItems', '');
    await maker.draw();
    expect(saved()).toEqual({ assemblyItems: '', assemblyDestination: 0 });
  });

  it('asks the driver value on the inventory, already filled from the profile', async () => {
    const contact = ref(client({ driver_value: '6000' }, {}));
    const maker = await open(contact, 'inventory');
    expect(maker.form.driverCost).toBe('R$ 6.000,00');
    maker.edit('driverCost', 'R$ 6.500,00');
    await maker.draw();
    expect(saved()).toEqual({ driverCost: 'R$ 6.500,00' });
  });

  it('never touches a contract that already went out', async () => {
    const maker = await open(
      ref(
        client({ budget_value: 'R$ 5.200,00' }, { budget_value: T }, 'signed')
      )
    );
    expect(maker.form.freightValue).toBe('R$ 6.000,00');
  });
});

import { useConversationLabels } from '../useConversationLabels';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { emitter } from 'shared/helpers/mitt';
import { beginConversationLabelMutation } from 'dashboard/helper/conversationLabelMutationQueue';
import { labelToasts } from 'dashboard/helper/rottaLabelToast';

vi.mock('dashboard/composables/store');

describe('useConversationLabels', () => {
  let store;
  let getters;

  beforeEach(() => {
    labelToasts.items.splice(0);
    store = {
      getters: {
        'conversationLabels/getConversationLabels': vi.fn(),
        'conversationLabels/hasConversationLabels': vi.fn(() => true),
      },
      dispatch: vi.fn(),
    };
    getters = {
      getSelectedChat: { value: { id: 1 } },
      'labels/getLabels': {
        value: [
          { id: 1, title: 'Label 1' },
          { id: 2, title: 'Label 2' },
          { id: 3, title: 'Label 3' },
        ],
      },
    };

    useStore.mockReturnValue(store);
    useStoreGetters.mockReturnValue(getters);
  });

  it('should return the correct computed properties', () => {
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
      'Label 2',
    ]);
    const { accountLabels, savedLabels, activeLabels, inactiveLabels } =
      useConversationLabels();

    expect(accountLabels.value).toEqual(getters['labels/getLabels'].value);
    expect(savedLabels.value).toEqual(['Label 1', 'Label 2']);
    expect(activeLabels.value).toEqual([
      { id: 1, title: 'Label 1' },
      { id: 2, title: 'Label 2' },
    ]);
    expect(inactiveLabels.value).toEqual([{ id: 3, title: 'Label 3' }]);
  });

  it('should update labels correctly', async () => {
    store.dispatch.mockResolvedValue(true);
    const { onUpdateLabels } = useConversationLabels();
    await onUpdateLabels(['Label 1', 'Label 3']);

    expect(store.dispatch).toHaveBeenCalledWith('conversationLabels/update', {
      conversationId: 1,
      labels: ['Label 1', 'Label 3'],
    });
    expect(store.dispatch).toHaveBeenCalledWith('labels/get', {
      forceNetwork: true,
    });
  });

  it('announces label additions and removals after a successful update', async () => {
    store.dispatch.mockResolvedValue(true);
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
      'Label 2',
    ]);
    const alerts = [];
    const collectAlert = ({ message }) => alerts.push(message);
    emitter.on('newToastMessage', collectAlert);

    const { onUpdateLabels } = useConversationLabels();
    await onUpdateLabels(['Label 1', 'Label 3']);

    emitter.off('newToastMessage', collectAlert);
    expect(alerts).toEqual([]);
    expect(
      labelToasts.items.map(item => [item.action, item.title]).reverse()
    ).toEqual([
      ['added', 'Label 3'],
      ['removed', 'Label 2'],
    ]);
  });

  it('does not announce a success that became stale while refreshing label counts', async () => {
    let finishLabelRefresh;
    const version = beginConversationLabelMutation([1]).get('1');
    store.dispatch
      .mockResolvedValueOnce({ status: 'success', version })
      .mockImplementationOnce(
        () =>
          new Promise(resolve => {
            finishLabelRefresh = resolve;
          })
      );
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
    ]);
    const alerts = [];
    const collectAlert = ({ message }) => alerts.push(message);
    emitter.on('newToastMessage', collectAlert);

    const { onUpdateLabels } = useConversationLabels();
    const update = onUpdateLabels(['Label 1', 'Label 2']);
    await vi.waitFor(() => expect(finishLabelRefresh).toBeTypeOf('function'));
    beginConversationLabelMutation([1]);
    finishLabelRefresh();
    await update;
    emitter.off('newToastMessage', collectAlert);

    expect(alerts).toEqual([]);
    expect(labelToasts.items).toEqual([]);
  });

  it('uses labels from the selected conversation until the cache is hydrated', () => {
    store.getters['conversationLabels/hasConversationLabels'].mockReturnValue(
      false
    );
    getters.getSelectedChat.value = {
      id: 42,
      labels: ['kelvin-caio'],
    };

    const { savedLabels } = useConversationLabels();

    expect(savedLabels.value).toEqual(['kelvin-caio']);
  });

  it('should add a label to the conversation', () => {
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
    ]);
    const { addLabelToConversation } = useConversationLabels();

    addLabelToConversation({ title: 'Label 2' });

    expect(store.dispatch).toHaveBeenCalledWith('conversationLabels/update', {
      conversationId: 1,
      labels: ['Label 1', 'Label 2'],
    });
  });

  it('should remove a label from the conversation', () => {
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
      'Label 2',
    ]);
    const { removeLabelFromConversation } = useConversationLabels();

    removeLabelFromConversation('Label 2');

    expect(store.dispatch).toHaveBeenCalledWith('conversationLabels/update', {
      conversationId: 1,
      labels: ['Label 1'],
    });
  });

  it('sends only the archived label and emits a danger toast when archiving', async () => {
    store.dispatch.mockResolvedValue(true);
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'primeiro-contato',
      'orcamento-feito',
    ]);
    getters['labels/getLabels'].value = [
      { id: 1, title: 'primeiro-contato' },
      { id: 2, title: 'orcamento-feito' },
      { id: 3, title: '[1] arquivado' },
    ];
    const alerts = [];
    const collectAlert = payload => alerts.push(payload);
    emitter.on('newToastMessage', collectAlert);

    const { onUpdateLabels } = useConversationLabels();
    await onUpdateLabels([
      'primeiro-contato',
      'orcamento-feito',
      '[1] arquivado',
    ]);

    emitter.off('newToastMessage', collectAlert);
    expect(store.dispatch).toHaveBeenCalledWith('conversationLabels/update', {
      conversationId: 1,
      labels: ['[1] arquivado'],
    });
    expect(labelToasts.items).toContainEqual(
      expect.objectContaining({ action: 'added', danger: true })
    );
  });

  it('uses the latest local intent when labels are clicked before the first request finishes', async () => {
    let resolveFirst;
    store.getters['conversationLabels/getConversationLabels'].mockReturnValue([
      'Label 1',
    ]);
    store.dispatch
      .mockImplementationOnce(
        () =>
          new Promise(resolve => {
            resolveFirst = resolve;
          })
      )
      .mockResolvedValueOnce({ status: 'success' });

    const {
      addLabelToConversation,
      removeLabelFromConversation,
      activeLabels,
    } = useConversationLabels();
    const add = addLabelToConversation({ title: 'Label 2' });

    await vi.waitFor(() => expect(resolveFirst).toBeTypeOf('function'));
    expect(activeLabels.value.map(({ title }) => title)).toEqual([
      'Label 1',
      'Label 2',
    ]);

    const remove = removeLabelFromConversation('Label 2');
    expect(activeLabels.value.map(({ title }) => title)).toEqual(['Label 1']);

    resolveFirst({ status: 'superseded' });
    await Promise.all([add, remove]);

    expect(
      store.dispatch.mock.calls
        .map(([, payload]) => payload)
        .filter(payload => payload?.conversationId)
    ).toEqual([
      { conversationId: 1, labels: ['Label 1', 'Label 2'] },
      { conversationId: 1, labels: ['Label 1'] },
    ]);
  });
});

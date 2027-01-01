<script setup>
import {
  ref,
  unref,
  provide,
  computed,
  watch,
  onMounted,
  onBeforeUnmount,
  nextTick,
} from 'vue';
import { useStore } from 'vuex';
import { useRoute, useRouter } from 'vue-router';
import { isEmailConversation } from 'dashboard/helper/emailConversation';
import {
  useMapGetter,
  useFunctionGetter,
} from 'dashboard/composables/store.js';

import ChatListHeader from './ChatListHeader.vue';
import PickupSortButton from 'dashboard/components-next/Conversation/Pickups/PickupSortButton.vue';
import { usePickupSort } from 'dashboard/composables/usePickupSort';
import {
  CLOSED_PICKUP_LABEL,
  comparePickupSchedules,
} from 'dashboard/helper/rottaPickup';
import { openPayments } from 'dashboard/helper/rottaPayments';
import { may } from 'dashboard/helper/rottaTeam';
import ConversationList from './ConversationList.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ConversationFilter from 'next/filter/ConversationFilter.vue';
import SaveCustomView from 'next/filter/SaveCustomView.vue';
import DeleteCustomViews from 'dashboard/routes/dashboard/customviews/DeleteCustomViews.vue';
import ConversationBulkActions from './widgets/conversation/conversationBulkActions/Index.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

import { useUISettings } from 'dashboard/composables/useUISettings';
import { useAlert } from 'dashboard/composables';
import { useBulkActions } from 'dashboard/composables/chatlist/useBulkActions';
import { useFilter } from 'shared/composables/useFilter';
import { useTrack } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import {
  useCamelCase,
  useSnakeCase,
} from 'dashboard/composables/useTransformKeys';
import { useEmitter } from 'dashboard/composables/emitter';

import wootConstants from 'dashboard/constants/globals';
import advancedFilterOptions from './widgets/conversation/advancedFilterItems';
import filterQueryGenerator from '../helper/filterQueryGenerator.js';
import languages from 'dashboard/components/widgets/conversation/advancedFilterItems/languages';
import countries from 'shared/constants/countries';
import { generateValuesForEditCustomViews } from 'dashboard/helper/customViewsHelper';
import {
  getLabelFilterOptions,
  getLabelPresentationColor,
  getLabelPresentationTitle,
} from 'dashboard/helper/rottaLabelPresentation';
import { getConversationSearchResults } from 'dashboard/helper/conversationSearch';
import {
  applyConversationReadState,
  subscribeToConversationReadState,
} from 'dashboard/helper/conversationReadState';
import { conversationListPageURL } from '../helper/URLHelper';
import ConversationApi from 'dashboard/api/inbox/conversation';
import {
  isOnMentionsView,
  isOnParticipatingView,
  isOnUnattendedView,
} from '../store/modules/conversations/helpers/actionHelpers';
import { matchesFilters } from '../store/modules/conversations/helpers/filterHelpers';
import { CONVERSATION_EVENTS } from '../helper/AnalyticsHelper/events';
import { conversationActivityTimestamp } from 'shared/helpers/timeHelper';
import { isSidebarLabelTitle } from '../store/modules/labels';

const props = defineProps({
  conversationInbox: { type: [String, Number], default: 0 },
  teamId: { type: [String, Number], default: 0 },
  label: { type: String, default: '' },
  conversationType: { type: String, default: '' },
  conversationStatus: { type: String, default: '' },
  foldersId: { type: [String, Number], default: 0 },
  showConversationList: { default: true, type: Boolean },
  isOnExpandedLayout: { default: false, type: Boolean },
});

const emit = defineEmits(['conversationLoad']);
const { uiSettings, updateUISettings } = useUISettings();
const { t } = useI18n();
const router = useRouter();
const route = useRoute();
const store = useStore();

const activeAssigneeTab = ref(wootConstants.ASSIGNEE_TYPE.ALL);
const defaultConversationStatus = (() => {
  if (props.conversationStatus) return props.conversationStatus;
  if (
    isSidebarLabelTitle(props.label, 'finalized') ||
    isSidebarLabelTitle(props.label, 'contractIssuance')
  ) {
    return wootConstants.STATUS_TYPE.ALL;
  }
  if (
    !props.conversationType &&
    !props.conversationInbox &&
    !props.label &&
    !props.teamId
  ) {
    return wootConstants.STATUS_TYPE.ALL;
  }
  return wootConstants.STATUS_TYPE.OPEN;
})();
const activeStatus = ref(defaultConversationStatus);
const activeSortBy = ref(wootConstants.SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC);
const showAdvancedFilters = ref(false);
// chatsOnView is to store the chats that are currently visible on the screen,
// which mirrors the conversationList.
const chatsOnView = ref([]);
const foldersQuery = ref({});
const showAddFoldersModal = ref(false);
const showDeleteFoldersModal = ref(false);
const appliedFilter = ref([]);
const conversationListWidth = ref(340);
const isResizingConversationList = ref(false);
const resizeStartX = ref(0);
const resizeStartWidth = ref(340);
const resizeConversationsLabel = 'Redimensionar lista de conversas';
const noSearchResultsLabel = 'Nenhuma conversa encontrada.';
const searchErrorLabel =
  'Não foi possível concluir a pesquisa. Os resultados já encontrados foram mantidos.';
const retrySearchLabel = 'Tentar novamente';
const conversationSearchQuery = ref('');
const isMarkingAllAsRead = ref(false);
const remoteSearchResults = ref(null);
const unsubscribeSearchReadState = subscribeToConversationReadState(
  store,
  readState => {
    remoteSearchResults.value = applyConversationReadState(
      remoteSearchResults.value,
      readState
    );
  }
);
const isSearchingConversations = ref(false);
const conversationSearchError = ref(false);
const searchHasMore = ref(false);
let searchPage = 1;
let conversationSearchController = null;
const conversationsPerPage = 25;
let conversationSearchTimer = null;
let conversationSearchRequestId = 0;
let resetFetchQueued = false;
let isChatListUnmounted = false;
const advancedFilterTypes = ref(
  advancedFilterOptions.map(filter => ({
    ...filter,
    attributeName: t(`FILTER.ATTRIBUTES.${filter.attributeI18nKey}`),
  }))
);

const currentUser = useMapGetter('getCurrentUser');
const chatLists = useMapGetter('getFilteredConversations');
const mineChatsList = useMapGetter('getMineChats');
const allChatList = useMapGetter('getAllStatusChats');
const unAssignedChatsList = useMapGetter('getUnAssignedChats');
const participatingChatsList = useMapGetter('getParticipatingChats');
const chatListLoading = useMapGetter('getChatListLoadingStatus');
const activeInbox = useMapGetter('getSelectedInbox');
const conversationStats = useMapGetter('conversationStats/getStats');
const appliedFilters = useMapGetter('getAppliedConversationFiltersV2');
const folders = useMapGetter('customViews/getConversationCustomViews');
const agentList = useMapGetter('agents/getAgents');
const teamsList = useMapGetter('teams/getTeams');
const inboxesList = useMapGetter('inboxes/getInboxes');
const campaigns = useMapGetter('campaigns/getAllCampaigns');
const labels = useMapGetter('labels/getLabels');
// We can't useFunctionGetter here since it needs to be called on setup?
const getTeamFn = useMapGetter('teams/getTeam');
const getConversationById = useMapGetter('getConversationById');

const {
  selectedConversations,
  selectConversation,
  deSelectConversation,
  selectAllConversations,
  resetBulkActions,
  isConversationSelected,
  onAssignLabels,
  onRemoveLabels,
} = useBulkActions();

const {
  initializeStatusAndAssigneeFilterToModal,
  initializeInboxTeamAndLabelFilterToModal,
} = useFilter({
  filteri18nKey: 'FILTER',
  attributeModel: 'conversation_attribute',
});

// computed

const hasAppliedFilters = computed(() => {
  return appliedFilters.value.length !== 0;
});

const activeFolder = computed(() => {
  if (props.foldersId) {
    const activeView = folders.value.filter(
      view => view.id === Number(props.foldersId)
    );
    const [firstValue] = activeView;
    return firstValue;
  }
  return undefined;
});

const getContact = useMapGetter('contacts/getContact');
const folderContactId = useMapGetter('customViews/getActiveFolderContactId');

const activeFolderName = computed(() => {
  return activeFolder.value?.name;
});

const hasActiveFolders = computed(() => {
  return Boolean(activeFolder.value && props.foldersId !== 0);
});

const hasAppliedFiltersOrActiveFolders = computed(() => {
  return hasAppliedFilters.value || hasActiveFolders.value;
});

const currentUserDetails = computed(() => {
  const { id, name } = currentUser.value;
  return { id, name };
});

const showAssigneeInConversationCard = computed(() => {
  return (
    hasAppliedFiltersOrActiveFolders.value ||
    activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.ALL
  );
});

const currentPageFilterKey = computed(() => {
  return hasAppliedFiltersOrActiveFolders.value
    ? 'appliedFilters'
    : activeAssigneeTab.value;
});

const inbox = useFunctionGetter('inboxes/getInbox', activeInbox);
const currentPage = useFunctionGetter(
  'conversationPage/getCurrentPageFilter',
  activeAssigneeTab
);
const currentFiltersPage = useFunctionGetter(
  'conversationPage/getCurrentPageFilter',
  currentPageFilterKey
);
const hasCurrentPageEndReached = useFunctionGetter(
  'conversationPage/getHasEndReached',
  currentPageFilterKey
);

const conversationCustomAttributes = useFunctionGetter(
  'attributes/getAttributesByModel',
  'conversation_attribute'
);

const activeAssigneeTabCount = computed(() => {
  return conversationStats.value.allCount || 0;
});

const labelRouteKey = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLocaleLowerCase('pt-BR')
    .replace(/[^a-z0-9]+/g, '-');

const activeLabelTitle = computed(() => {
  if (!props.label) return '';

  const requestedKey = labelRouteKey(props.label);
  const matchingLabel = labels.value.find(
    label => labelRouteKey(label.title) === requestedKey
  );

  return matchingLabel?.title || props.label;
});

const activeLabelRecord = computed(() =>
  labels.value.find(label => label.title === activeLabelTitle.value)
);

const activeLabelDisplayTitle = computed(() => {
  if (!activeLabelTitle.value) return '';
  return activeLabelRecord.value
    ? getLabelPresentationTitle(activeLabelRecord.value)
    : activeLabelTitle.value;
});

const activeLabelColor = computed(() =>
  activeLabelRecord.value
    ? getLabelPresentationColor(activeLabelRecord.value)
    : ''
);

const isClosedPickupView = computed(
  () => labelRouteKey(activeLabelTitle.value) === CLOSED_PICKUP_LABEL
);
const pickupSort = usePickupSort();

const activeLabelCount = computed(() => {
  if (!props.label) return null;

  return Number(conversationStats.value.allCount || 0);
});

const conversationListPagination = computed(() => {
  const hasChatsOnView =
    chatsOnView.value &&
    Array.isArray(chatsOnView.value) &&
    !chatsOnView.value.length;
  const isNoFiltersOrFoldersAndChatListNotEmpty =
    !hasAppliedFiltersOrActiveFolders.value && hasChatsOnView;
  const isUnderPerPage =
    chatsOnView.value.length < conversationsPerPage &&
    activeAssigneeTabCount.value < conversationsPerPage &&
    activeAssigneeTabCount.value > chatsOnView.value.length;

  if (isNoFiltersOrFoldersAndChatListNotEmpty && isUnderPerPage) {
    return 1;
  }

  return currentPage.value + 1;
});

const isSpecialConversationView = computed(() =>
  [
    wootConstants.CONVERSATION_TYPE.AWAITING_REPLY,
    wootConstants.CONVERSATION_TYPE.UNREAD,
    wootConstants.CONVERSATION_TYPE.PRIORITY,
  ].includes(props.conversationType)
);

const conversationFilters = computed(() => {
  return {
    inboxId: props.conversationInbox ? props.conversationInbox : undefined,
    assigneeType: isSpecialConversationView.value
      ? wootConstants.ASSIGNEE_TYPE.ALL
      : activeAssigneeTab.value,
    status: props.label ? wootConstants.STATUS_TYPE.ALL : activeStatus.value,
    sortBy: isClosedPickupView.value ? pickupSort.value : activeSortBy.value,
    page: conversationListPagination.value,
    labels: activeLabelTitle.value ? [activeLabelTitle.value] : undefined,
    teamId: props.teamId || undefined,
    conversationType: props.conversationType || undefined,
    perPage: conversationsPerPage,
  };
});

const activeTeam = computed(() => {
  if (props.teamId) {
    return getTeamFn.value(props.teamId);
  }
  return {};
});

const pageTitle = computed(() => {
  if (hasAppliedFilters.value) {
    return t('CHAT_LIST.TAB_HEADING');
  }
  if (inbox.value.name) {
    return inbox.value.name;
  }
  if (activeTeam.value.name) {
    return activeTeam.value.name;
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.ARCHIVED) {
    return 'Arquivados';
  }
  if (props.label) {
    return activeLabelDisplayTitle.value;
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.MENTION) {
    return t('CHAT_LIST.MENTION_HEADING');
  }
  if (
    props.conversationType === wootConstants.CONVERSATION_TYPE.PARTICIPATING
  ) {
    return t('CONVERSATION_PARTICIPANTS.SIDEBAR_MENU_TITLE');
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.UNATTENDED) {
    return t('CHAT_LIST.UNATTENDED_HEADING');
  }
  if (
    [
      wootConstants.CONVERSATION_TYPE.AWAITING_REPLY,
      wootConstants.CONVERSATION_TYPE.UNREAD,
    ].includes(props.conversationType)
  ) {
    return 'Não lidas';
  }
  if (props.conversationType === wootConstants.CONVERSATION_TYPE.PRIORITY) {
    return 'ACOMPANHE';
  }
  if (hasActiveFolders.value) {
    return activeFolder.value.name;
  }
  return 'Todas as conversas';
});

const searchScopeLabel = computed(() => {
  if (props.label) return activeLabelDisplayTitle.value;
  if (
    props.conversationInbox ||
    props.teamId ||
    props.conversationType ||
    hasActiveFolders.value
  ) {
    return pageTitle.value;
  }
  return '';
});

function filterByAssigneeTab(conversations) {
  if (activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.ME) {
    return conversations.filter(
      c => c.meta?.assignee?.id === currentUser.value?.id
    );
  }
  if (activeAssigneeTab.value === wootConstants.ASSIGNEE_TYPE.UNASSIGNED) {
    return conversations.filter(c => !c.meta?.assignee);
  }
  return [...conversations];
}

function sortByUnreadStatus(conversations) {
  return [...conversations].sort((a, b) => {
    const unreadCountDiff = (b.unread_count || 0) - (a.unread_count || 0);
    if (unreadCountDiff !== 0) return unreadCountDiff;

    return conversationActivityTimestamp(b) - conversationActivityTimestamp(a);
  });
}

function isPinnedConversation(conversation) {
  const value = conversation?.custom_attributes?.rotta_pinned;
  return value === true || value === 1 || value === 'true' || value === '1';
}

function sortByRottaOrder(conversations) {
  return [...conversations].sort((a, b) => {
    const pinnedDifference =
      Number(isPinnedConversation(b)) - Number(isPinnedConversation(a));
    if (pinnedDifference !== 0) return pinnedDifference;

    return conversationActivityTimestamp(b) - conversationActivityTimestamp(a);
  });
}

const conversationList = computed(() => {
  let localConversationList = [];

  if (!hasAppliedFiltersOrActiveFolders.value) {
    const filters = conversationFilters.value;
    if (isSpecialConversationView.value) {
      localConversationList = [...allChatList.value(filters)];
    } else if (
      props.conversationType === wootConstants.CONVERSATION_TYPE.PARTICIPATING
    ) {
      localConversationList = filterByAssigneeTab(
        participatingChatsList.value(filters)
      );
    } else if (activeAssigneeTab.value === 'me') {
      localConversationList = [...mineChatsList.value(filters)];
    } else if (activeAssigneeTab.value === 'unassigned') {
      localConversationList = [...unAssignedChatsList.value(filters)];
    } else {
      localConversationList = [...allChatList.value(filters)];
    }
  } else {
    localConversationList = [...chatLists.value];
  }

  // Rotta: e-mails live only in the Gmail tab; the conversation lists are
  // for WhatsApp. A screen opened on a specific inbox still shows it.
  if (!props.conversationInbox) {
    localConversationList = localConversationList.filter(
      conversation => !isEmailConversation(conversation)
    );
  }

  if (activeFolder.value) {
    const { payload } = activeFolder.value.query;
    localConversationList = localConversationList.filter(conversation => {
      return matchesFilters(conversation, payload);
    });
  }

  if (
    !hasAppliedFiltersOrActiveFolders.value &&
    activeSortBy.value === wootConstants.SORT_BY_TYPE.UNREAD
  ) {
    localConversationList = sortByUnreadStatus(localConversationList);
  }

  if (isClosedPickupView.value) {
    return localConversationList.sort((a, b) =>
      comparePickupSchedules(a, b, pickupSort.value === 'pickup_desc')
    );
  }
  return sortByRottaOrder(localConversationList);
});

const filteredConversationList = computed(() => {
  const query = conversationSearchQuery.value.trim();
  if (!query) return conversationList.value;

  return getConversationSearchResults({
    remoteResults: remoteSearchResults.value || [],
    localResults: conversationList.value,
    query,
  });
});

const showRottaConversationShortcuts = computed(() => {
  return (
    !hasAppliedFiltersOrActiveFolders.value &&
    !props.conversationInbox &&
    !props.teamId &&
    !props.label &&
    !props.foldersId &&
    !props.conversationType
  );
});

const labelFilterOptions = computed(() => getLabelFilterOptions(labels.value));

const showLabelFilter = computed(() => {
  return (
    !hasAppliedFiltersOrActiveFolders.value &&
    !props.conversationInbox &&
    !props.teamId &&
    !props.foldersId &&
    !props.conversationType
  );
});

// Label shortcuts act as tabs between "Todas" and the team's main label
// buckets, so they show on the all-conversations and label views.
const showListShortcuts = computed(
  () => showLabelFilter.value && !props.conversationStatus
);

const showEndOfListMessage = computed(() => {
  return !!(
    conversationList.value.length &&
    hasCurrentPageEndReached.value &&
    !chatListLoading.value &&
    !conversationSearchQuery.value.trim()
  );
});

const allConversationsSelected = computed(() => {
  return (
    conversationList.value.length === selectedConversations.value.length &&
    conversationList.value.every(el =>
      selectedConversations.value.includes(el.id)
    )
  );
});

// ---------------------- Methods -----------------------
function setFiltersFromUISettings() {
  const { conversations_filter_by: filterBy = {} } = uiSettings.value;
  const { status, order_by: orderBy } = filterBy;
  activeStatus.value =
    props.conversationStatus ||
    (defaultConversationStatus === wootConstants.STATUS_TYPE.ALL
      ? wootConstants.STATUS_TYPE.ALL
      : status || defaultConversationStatus);
  activeSortBy.value = Object.values(wootConstants.SORT_BY_TYPE).includes(
    orderBy
  )
    ? orderBy
    : wootConstants.SORT_BY_TYPE.LAST_ACTIVITY_AT_DESC;
}

function emitConversationLoaded() {
  emit('conversationLoad');
}

function fetchFilteredConversations(payload) {
  payload = useSnakeCase(payload);
  let page = currentFiltersPage.value + 1;
  store
    .dispatch('fetchFilteredConversations', {
      queryData: filterQueryGenerator(payload),
      page,
      sortBy: isClosedPickupView.value ? pickupSort.value : undefined,
    })
    .catch(() => useAlert(t('CHAT_LIST.FETCH_ERROR')))
    // emit even on failure so a deep-linked conversation still loads via
    // fetchConversationIfUnavailable
    .finally(emitConversationLoaded);

  showAdvancedFilters.value = false;
}

function fetchSavedFilteredConversations(payload) {
  payload = useSnakeCase(payload);
  let page = currentFiltersPage.value + 1;
  store
    .dispatch('fetchFilteredConversations', {
      queryData: payload,
      page,
    })
    .catch(() => useAlert(t('CHAT_LIST.FETCH_ERROR')))
    .finally(emitConversationLoaded);
}

function onApplyFilter(payload) {
  payload = useSnakeCase(payload);
  resetBulkActions();
  foldersQuery.value = filterQueryGenerator(payload);
  store.dispatch('conversationPage/reset');
  store.dispatch('emptyAllConversations');
  fetchFilteredConversations(payload);
}

function closeAdvanceFiltersModal() {
  showAdvancedFilters.value = false;
  appliedFilter.value = [];
}

function onUpdateSavedFilter(payload, folderName) {
  const transformedPayload = useSnakeCase(payload);
  const payloadData = {
    ...unref(activeFolder),
    name: unref(folderName),
    query: filterQueryGenerator(transformedPayload),
  };
  store.dispatch('customViews/update', payloadData);
  closeAdvanceFiltersModal();
}

function onClickOpenAddFoldersModal() {
  showAddFoldersModal.value = true;
}

function onCloseAddFoldersModal() {
  showAddFoldersModal.value = false;
}

function onClickOpenDeleteFoldersModal() {
  showDeleteFoldersModal.value = true;
}

function onCloseDeleteFoldersModal() {
  showDeleteFoldersModal.value = false;
}

function setParamsForEditFolderModal() {
  // Here we are setting the params for edit folder modal to show the existing values.

  // For agent, team, inboxes,and campaigns we get only the id's from the query.
  // So we are mapping the id's to the actual values.

  // For labels we get the name of the label from the query.
  // If we delete the label from the label list then we will not be able to show the label name.

  // For custom attributes we get only attribute key.
  // So we are mapping it to find the input type of the attribute to show in the edit folder modal.
  return {
    agents: agentList.value,
    teams: teamsList.value,
    inboxes: inboxesList.value,
    labels: labels.value,
    campaigns: campaigns.value,
    contacts: [getContact.value(folderContactId.value)],
    languages: languages,
    countries: countries,
    priority: [
      { id: 'low', name: t('CONVERSATION.PRIORITY.OPTIONS.LOW') },
      { id: 'medium', name: t('CONVERSATION.PRIORITY.OPTIONS.MEDIUM') },
      { id: 'high', name: t('CONVERSATION.PRIORITY.OPTIONS.HIGH') },
      { id: 'urgent', name: t('CONVERSATION.PRIORITY.OPTIONS.URGENT') },
    ],
    filterTypes: advancedFilterTypes.value,
    allCustomAttributes: conversationCustomAttributes.value,
  };
}

function initializeExistingFilterToModal() {
  const statusFilter = initializeStatusAndAssigneeFilterToModal(
    activeStatus.value,
    currentUserDetails.value,
    activeAssigneeTab.value
  );
  // TODO: Remove the usage of useCamelCase after migrating useFilter to camelcase
  if (statusFilter) {
    appliedFilter.value = [...appliedFilter.value, useCamelCase(statusFilter)];
  }

  // TODO: Remove the usage of useCamelCase after migrating useFilter to camelcase
  const otherFilters = initializeInboxTeamAndLabelFilterToModal(
    props.conversationInbox,
    inbox.value,
    props.teamId,
    activeTeam.value,
    props.label
  ).map(useCamelCase);

  appliedFilter.value = [...appliedFilter.value, ...otherFilters];
}

function initializeFolderToFilterModal(newActiveFolder) {
  // Here we are setting the params for edit folder modal.
  //  To show the existing values. when we click on edit folder button.

  // Here we get the query from the active folder.
  // And we are mapping the query to the actual values.
  // To show in the edit folder modal by the help of generateValuesForEditCustomViews helper.
  const query = unref(newActiveFolder)?.query?.payload;
  if (!Array.isArray(query)) return;

  const newFilters = query.map(filter => {
    const transformed = useCamelCase(filter);
    const values = Array.isArray(transformed.values)
      ? generateValuesForEditCustomViews(
          useSnakeCase(filter),
          setParamsForEditFolderModal()
        )
      : [];

    return {
      attributeKey: transformed.attributeKey,
      attributeModel: transformed.attributeModel,
      customAttributeType: transformed.customAttributeType,
      filterOperator: transformed.filterOperator,
      queryOperator: transformed.queryOperator ?? 'and',
      values,
    };
  });

  appliedFilter.value = [...appliedFilter.value, ...newFilters];
}

function initalizeAppliedFiltersToModal() {
  appliedFilter.value = [...appliedFilters.value];
}

function onToggleAdvanceFiltersModal() {
  if (showAdvancedFilters.value === true) {
    closeAdvanceFiltersModal();
    return;
  }

  if (!hasAppliedFilters.value && !hasActiveFolders.value) {
    initializeExistingFilterToModal();
  }
  if (hasActiveFolders.value) {
    initializeFolderToFilterModal(activeFolder.value);
  }
  if (hasAppliedFilters.value) {
    initalizeAppliedFiltersToModal();
  }

  showAdvancedFilters.value = true;
}

function fetchConversations() {
  store.dispatch('updateChatListFilters', conversationFilters.value);
  store.dispatch('fetchAllConversations').then(emitConversationLoaded);
}

function resetAndFetchData() {
  if (resetFetchQueued) return;
  resetFetchQueued = true;
  nextTick(() => {
    resetFetchQueued = false;
    if (isChatListUnmounted) return;

    appliedFilter.value = [];
    resetBulkActions();
    store.dispatch('conversationPage/reset');
    store.dispatch('emptyAllConversations');
    store.dispatch('clearConversationFilters');
    if (hasActiveFolders.value) {
      const payload = activeFolder.value.query;
      fetchSavedFilteredConversations(payload);
    }
    if (props.foldersId) {
      return;
    }
    fetchConversations();
  });
}

function refreshActiveLabelStats() {
  if (!props.label || hasAppliedFiltersOrActiveFolders.value) return;

  store.dispatch('conversationStats/getImmediately', conversationFilters.value);
}

function loadMoreConversations() {
  if (hasCurrentPageEndReached.value || chatListLoading.value) {
    return;
  }

  if (!hasAppliedFiltersOrActiveFolders.value) {
    fetchConversations();
  } else if (hasActiveFolders.value) {
    const payload = activeFolder.value.query;
    fetchSavedFilteredConversations(payload);
  } else if (hasAppliedFilters.value) {
    fetchFilteredConversations(appliedFilters.value);
  }
}

function onBasicFilterChange(value, type) {
  if (type === 'status') {
    if (props.conversationStatus) return;
    activeStatus.value = value;
  } else {
    activeSortBy.value = value;
  }
  resetAndFetchData();
}

function onStatusChipChange(status) {
  if (status === activeStatus.value) return;
  store.dispatch('setChatStatusFilter', status);
  updateUISettings({
    conversations_filter_by: {
      status,
      order_by: activeSortBy.value,
    },
  });
  onBasicFilterChange(status, 'status');
}

function onLabelFilterChange(labelTitle) {
  const accountId = route.params.accountId;

  if (!labelTitle) {
    router.push({ name: 'home', params: { accountId } });
    return;
  }

  router.push({
    name: 'label_conversations',
    params: { accountId, label: labelTitle },
  });
}

function openLastSavedItemInFolder() {
  const lastItemOfFolder = folders.value[folders.value.length - 1];
  const lastItemId = lastItemOfFolder.id;
  router.push({
    name: 'folder_conversations',
    params: { id: lastItemId },
  });
}

function openLastItemAfterDeleteInFolder() {
  if (folders.value.length > 0) {
    openLastSavedItemInFolder();
  } else {
    router.push({ name: 'home' });
    fetchConversations();
  }
}

function redirectToConversationList() {
  const {
    params: { accountId, inbox_id: inboxId, label, teamId },
    name,
  } = route;

  let conversationType = '';
  if (isOnMentionsView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.MENTION;
  } else if (isOnParticipatingView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.PARTICIPATING;
  } else if (isOnUnattendedView({ route: { name } })) {
    conversationType = wootConstants.CONVERSATION_TYPE.UNATTENDED;
  } else if (
    name === 'conversation_awaiting_reply' ||
    name === 'conversation_through_awaiting_reply'
  ) {
    conversationType = wootConstants.CONVERSATION_TYPE.AWAITING_REPLY;
  } else if (
    name === 'conversation_unread' ||
    name === 'conversation_through_unread'
  ) {
    conversationType = wootConstants.CONVERSATION_TYPE.UNREAD;
  } else if (
    name === 'conversation_priority' ||
    name === 'conversation_through_priority'
  ) {
    conversationType = wootConstants.CONVERSATION_TYPE.PRIORITY;
  } else if (
    name === 'archived_conversations' ||
    name === 'archived_conversation'
  ) {
    conversationType = wootConstants.CONVERSATION_TYPE.ARCHIVED;
  }
  router.push(
    conversationListPageURL({
      accountId,
      conversationType: conversationType,
      customViewId: props.foldersId,
      inboxId,
      label,
      teamId,
    })
  );
}

async function assignPriority(priority, conversationId = null) {
  store.dispatch('setCurrentChatPriority', {
    priority,
    conversationId,
  });
  store.dispatch('assignPriority', { conversationId, priority }).then(() => {
    useTrack(CONVERSATION_EVENTS.CHANGE_PRIORITY, {
      newValue: priority,
      from: 'Context menu',
    });
    useAlert(
      t('CONVERSATION.PRIORITY.CHANGE_PRIORITY.SUCCESSFUL', {
        priority,
        conversationId,
      })
    );
  });
}

async function togglePinned(conversationId) {
  const conversation = getConversationById.value(conversationId);
  const pinned = isPinnedConversation(conversation);
  try {
    await store.dispatch('updateCustomAttributes', {
      conversationId,
      customAttributes: { rotta_pinned: !pinned },
    });
    // The conversation list is re-sorted as soon as the store receives the
    // update. Keep the message consistent with the state the user changed,
    // instead of reading the already-reactive value after the dispatch.
    useAlert(pinned ? 'Conversa desafixada.' : 'Conversa fixada.');
  } catch (error) {
    useAlert(
      'Não foi possível atualizar a fixação da conversa. Tente novamente.'
    );
  }
}

async function markAsUnread(conversationId) {
  try {
    await store.dispatch('markMessagesUnread', {
      id: conversationId,
    });
    redirectToConversationList();
  } catch (error) {
    // Ignore error
  }
}
async function markAsRead(conversationId) {
  try {
    await store.dispatch('markMessagesRead', {
      id: conversationId,
      readSource: 'agent',
    });
  } catch (error) {
    // Ignore error
  }
}

async function markAllVisibleAsRead() {
  const unreadConversationIds = conversationList.value
    .filter(conversation => Number(conversation.unread_count) > 0)
    .map(conversation => conversation.id);

  if (!unreadConversationIds.length) {
    useAlert('Não há conversas não lidas nesta lista.');
    return;
  }

  isMarkingAllAsRead.value = true;
  try {
    await Promise.all(unreadConversationIds.map(id => markAsRead(id)));
    useAlert(
      `${unreadConversationIds.length} conversa(s) marcada(s) como lida(s).`
    );
  } finally {
    isMarkingAllAsRead.value = false;
  }
}

async function searchConversationsRemotely(query, requestId, page = 1) {
  const normalizedQuery = query.trim();
  if (requestId !== conversationSearchRequestId) return;

  if (normalizedQuery.length < 2) {
    remoteSearchResults.value = null;
    isSearchingConversations.value = false;
    return;
  }

  isSearchingConversations.value = true;
  conversationSearchError.value = false;
  conversationSearchController = new AbortController();
  try {
    const {
      labels: scopeLabels,
      inboxId,
      teamId,
      conversationType,
    } = conversationFilters.value;
    const { data } = await ConversationApi.lookup(
      {
        page,
        perPage: 50,
        q: normalizedQuery,
        scope: { labels: scopeLabels, inboxId, teamId, conversationType },
      },
      { signal: conversationSearchController.signal }
    );
    if (requestId === conversationSearchRequestId) {
      const records = data.data?.payload || data.payload || [];
      remoteSearchResults.value =
        page === 1 ? records : [...remoteSearchResults.value, ...records];
      searchPage = page;
      searchHasMore.value = records.length === 50;
    }
  } catch (error) {
    if (requestId === conversationSearchRequestId) {
      conversationSearchError.value = true;
    }
  } finally {
    if (requestId === conversationSearchRequestId) {
      isSearchingConversations.value = false;
    }
  }
}

function scheduleConversationSearch(query) {
  conversationSearchRequestId += 1;
  const requestId = conversationSearchRequestId;
  clearTimeout(conversationSearchTimer);
  conversationSearchController?.abort();
  remoteSearchResults.value = null;
  conversationSearchError.value = false;
  searchHasMore.value = false;
  searchPage = 1;
  isSearchingConversations.value = query.trim().length >= 2;
  conversationSearchTimer = setTimeout(
    () => searchConversationsRemotely(query, requestId),
    200
  );
}

function loadMoreSearchResults() {
  if (isSearchingConversations.value || !searchHasMore.value) return;
  searchConversationsRemotely(
    conversationSearchQuery.value,
    conversationSearchRequestId,
    searchPage + 1
  );
}

function retryConversationSearch() {
  searchConversationsRemotely(
    conversationSearchQuery.value,
    conversationSearchRequestId
  );
}

function toggleSelectAll(check) {
  selectAllConversations(check, conversationList);
}

// The list may grow while the open chat keeps room to read and reply.
const MIN_CONVERSATION_LIST_WIDTH = 300;
const MIN_CHAT_WIDTH = 480;
const resizeMaxWidth = ref(Infinity);

// Room on screen for the list: everything right of where it starts, minus
// the panels beside the chat (contact, AI) and a readable chat column.
const availableConversationListWidth = list => {
  if (!list) return Infinity;
  const { left } = list.getBoundingClientRect();
  const messages = document.querySelector('.rotta-message-list');
  const panels = messages
    ? Math.max(0, window.innerWidth - messages.getBoundingClientRect().right)
    : 0;
  return window.innerWidth - left - panels - MIN_CHAT_WIDTH;
};

const clampConversationListWidth = (width, max = Infinity) =>
  Math.max(MIN_CONVERSATION_LIST_WIDTH, Math.min(max, Math.round(width)));

const loadConversationListWidth = () => {
  const defaultWidth = window.innerWidth >= 1536 ? 412 : 340;
  const storedWidth = Number(
    window.localStorage.getItem('rotta-conversations-width')
  );
  conversationListWidth.value = clampConversationListWidth(
    storedWidth || defaultWidth
  );
};

const resizeConversationList = event => {
  if (!isResizingConversationList.value) return;

  conversationListWidth.value = clampConversationListWidth(
    resizeStartWidth.value + event.clientX - resizeStartX.value,
    resizeMaxWidth.value
  );
};

const stopResizingConversationList = () => {
  if (!isResizingConversationList.value) return;

  isResizingConversationList.value = false;
  window.removeEventListener('pointermove', resizeConversationList);
  window.removeEventListener('pointerup', stopResizingConversationList);
  document.body.classList.remove('rotta-is-resizing-conversations');
  window.localStorage.setItem(
    'rotta-conversations-width',
    String(conversationListWidth.value)
  );
};

const startResizingConversationList = event => {
  event.preventDefault();
  isResizingConversationList.value = true;
  resizeStartX.value = event.clientX;
  // Start from the width on screen: CSS may cap a stored width.
  const list = event.currentTarget?.closest?.('.rotta-conversations-list');
  resizeStartWidth.value = list?.offsetWidth || conversationListWidth.value;
  resizeMaxWidth.value = Math.max(
    resizeStartWidth.value,
    availableConversationListWidth(list)
  );
  window.addEventListener('pointermove', resizeConversationList);
  window.addEventListener('pointerup', stopResizingConversationList);
  document.body.classList.add('rotta-is-resizing-conversations');
};

useEmitter('fetch_conversation_stats', () => {
  if (hasAppliedFiltersOrActiveFolders.value) return;
  if (props.label) {
    refreshActiveLabelStats();
    return;
  }
  store.dispatch('conversationStats/get', conversationFilters.value);
});

onMounted(() => {
  loadConversationListWidth();
  store.dispatch('setChatListFilters', conversationFilters.value);
  setFiltersFromUISettings();
  store.dispatch('setChatStatusFilter', activeStatus.value);
  store.dispatch('setChatSortFilter', activeSortBy.value);
  resetAndFetchData();
  refreshActiveLabelStats();
  if (hasActiveFolders.value) {
    store.dispatch('campaigns/get');
  }
});

onBeforeUnmount(() => {
  unsubscribeSearchReadState();
  isChatListUnmounted = true;
  stopResizingConversationList();
  clearTimeout(conversationSearchTimer);
  conversationSearchRequestId += 1;
  conversationSearchController?.abort();
});

const deleteConversationDialogRef = ref(null);
const selectedConversationId = ref(null);

async function deleteConversation() {
  try {
    await store.dispatch('deleteConversation', selectedConversationId.value);
    redirectToConversationList();
    selectedConversationId.value = null;
    deleteConversationDialogRef.value.close();
    useAlert(t('CONVERSATION.SUCCESS_DELETE_CONVERSATION'));
  } catch (error) {
    useAlert(t('CONVERSATION.FAIL_DELETE_CONVERSATION'));
  }
}

const handleDelete = conversationId => {
  selectedConversationId.value = conversationId;
  deleteConversationDialogRef.value.open();
};

provide('selectConversation', selectConversation);
provide('deSelectConversation', deSelectConversation);
provide('assignLabels', onAssignLabels);
provide('removeLabels', onRemoveLabels);
provide('markAsUnread', markAsUnread);
provide('markAsRead', markAsRead);
provide('assignPriority', assignPriority);
provide('togglePinned', togglePinned);
provide('isConversationSelected', isConversationSelected);
provide('deleteConversation', handleDelete);

watch(pickupSort, () => {
  if (!isClosedPickupView.value) return;
  if (hasAppliedFilters.value) {
    onApplyFilter(appliedFilters.value);
    return;
  }
  resetAndFetchData();
});

watch(activeTeam, () => resetAndFetchData());

watch(
  computed(() => props.conversationInbox),
  () => resetAndFetchData()
);
watch(
  computed(() => props.label),
  () => {
    resetAndFetchData();
    refreshActiveLabelStats();
  }
);
watch(
  computed(() => props.conversationType),
  () => resetAndFetchData()
);

watch(
  computed(() => props.conversationStatus),
  value => {
    activeStatus.value = value || defaultConversationStatus;
    resetAndFetchData();
  }
);

watch(activeFolder, (newVal, oldVal) => {
  if (newVal !== oldVal) {
    store.dispatch('customViews/setActiveConversationFolder', newVal || null);
  }
  resetAndFetchData();
});

watch(chatLists, () => {
  chatsOnView.value = conversationList.value;
});

watch(conversationFilters, (newVal, oldVal) => {
  if (newVal !== oldVal) {
    store.dispatch('updateChatListFilters', newVal);
  }
});

watch(conversationSearchQuery, searchQuery => {
  scheduleConversationSearch(searchQuery);
});
</script>

<template>
  <div
    class="flex flex-col flex-shrink-0 conversations-list-wrap bg-n-surface-1 relative rotta-conversations-list"
    :style="{ '--rotta-conversation-list-width': `${conversationListWidth}px` }"
    :class="[{ hidden: !showConversationList }]"
  >
    <slot />
    <div
      class="rotta-chat-list-resizer"
      role="separator"
      aria-orientation="vertical"
      :aria-label="resizeConversationsLabel"
      @pointerdown="startResizingConversationList"
    >
      <span class="rotta-chat-list-resizer__grip" aria-hidden="true" />
    </div>
    <ChatListHeader
      :page-title="pageTitle"
      :title-color="activeLabelColor"
      :search-scope-label="searchScopeLabel"
      :show-list-shortcuts="showListShortcuts"
      :labels="labels"
      :has-applied-filters="hasAppliedFilters"
      :has-active-folders="hasActiveFolders"
      :is-on-expanded-layout="isOnExpandedLayout"
      :conversation-stats="conversationStats"
      :active-label-count="activeLabelCount"
      :is-list-loading="chatListLoading && !conversationList.length"
      :search-query="conversationSearchQuery"
      :label-filter-options="labelFilterOptions"
      :active-label-filter="activeLabelTitle"
      :show-label-filter="showLabelFilter"
      :show-rotta-shortcuts="showRottaConversationShortcuts"
      :is-marking-all-as-read="isMarkingAllAsRead"
      @add-folders="onClickOpenAddFoldersModal"
      @delete-folders="onClickOpenDeleteFoldersModal"
      @filters-modal="onToggleAdvanceFiltersModal"
      @reset-filters="resetAndFetchData"
      @basic-filter-change="onBasicFilterChange"
      @label-filter-change="onLabelFilterChange"
      @update-search-query="conversationSearchQuery = $event"
      @status-change="onStatusChipChange"
      @mark-all-as-read="markAllVisibleAsRead"
    >
      <template v-if="isClosedPickupView" #basic-filter>
        <button
          v-if="may('payments')"
          type="button"
          class="inline-flex min-h-8 shrink-0 items-center gap-1 rounded-lg border border-n-weak px-2 text-xs font-semibold text-n-slate-12 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          :title="$t('ROTTA_HUB.UPDATES.ALL_PAYMENTS')"
          :aria-label="$t('ROTTA_HUB.UPDATES.ALL_PAYMENTS')"
          @click="openPayments()"
        >
          <span class="i-lucide-wallet size-4" aria-hidden="true" />
        </button>
        <PickupSortButton v-model="pickupSort" />
      </template>
    </ChatListHeader>

    <TeleportWithDirection
      v-if="showAddFoldersModal"
      to="#saveFilterTeleportTarget"
    >
      <SaveCustomView
        v-model="appliedFilter"
        :custom-views-query="foldersQuery"
        :open-last-saved-item="openLastSavedItemInFolder"
        @close="onCloseAddFoldersModal"
      />
    </TeleportWithDirection>

    <DeleteCustomViews
      v-if="showDeleteFoldersModal"
      v-model:show="showDeleteFoldersModal"
      :active-custom-view="activeFolder"
      :custom-views-id="foldersId"
      :open-last-item-after-delete="openLastItemAfterDeleteInFolder"
      @close="onCloseDeleteFoldersModal"
    />

    <p
      v-if="
        !conversationSearchQuery.trim() &&
        !chatListLoading &&
        !conversationList.length
      "
      class="flex overflow-auto justify-center items-center p-4"
    >
      {{ $t('CHAT_LIST.LIST.404') }}
    </p>
    <p
      v-if="
        conversationSearchQuery.trim() &&
        !isSearchingConversations &&
        !conversationSearchError &&
        !filteredConversationList.length
      "
      class="flex overflow-auto justify-center items-center p-4 text-sm text-n-slate-10"
    >
      {{ noSearchResultsLabel }}
    </p>
    <div
      v-if="conversationSearchError"
      class="p-3 text-sm text-n-slate-11"
      role="status"
    >
      {{ searchErrorLabel }}
      <button
        class="text-n-brand underline ml-1"
        :disabled="isSearchingConversations"
        @click="retryConversationSearch"
      >
        {{ retrySearchLabel }}
      </button>
    </div>
    <ConversationBulkActions
      :conversations="selectedConversations"
      :all-conversations-selected="allConversationsSelected"
      :class="isOnExpandedLayout && 'sm:!w-[24rem] !w-full'"
      @select-all-conversations="toggleSelectAll"
    />
    <ConversationList
      :conversation-list="filteredConversationList"
      :is-loading="chatListLoading || isSearchingConversations"
      :search-mode="Boolean(conversationSearchQuery.trim())"
      :show-end-of-list-message="showEndOfListMessage"
      :label="label"
      :team-id="teamId"
      :folders-id="foldersId"
      :conversation-type="conversationType"
      :show-assignee="showAssigneeInConversationCard"
      :is-on-expanded-layout="isOnExpandedLayout"
      @load-more="
        conversationSearchQuery.trim()
          ? loadMoreSearchResults()
          : loadMoreConversations()
      "
    />
    <Dialog
      ref="deleteConversationDialogRef"
      type="alert"
      :title="
        $t('CONVERSATION.DELETE_CONVERSATION.TITLE', {
          conversationId: selectedConversationId,
        })
      "
      :description="$t('CONVERSATION.DELETE_CONVERSATION.DESCRIPTION')"
      :confirm-button-label="$t('CONVERSATION.DELETE_CONVERSATION.CONFIRM')"
      @confirm="deleteConversation"
      @close="selectedConversationId = null"
    />
    <TeleportWithDirection
      v-if="showAdvancedFilters"
      to="#conversationFilterTeleportTarget"
    >
      <ConversationFilter
        v-model="appliedFilter"
        :folder-name="activeFolderName"
        :is-folder-view="hasActiveFolders"
        @apply-filter="onApplyFilter"
        @update-folder="onUpdateSavedFilter"
        @close="closeAdvanceFiltersModal"
      />
    </TeleportWithDirection>
  </div>
</template>

<style scoped>
.rotta-conversations-list {
  width: var(--rotta-conversation-list-width, 340px);
  min-width: 300px;
  /* The drag stops where the open chat would get too narrow (ChatList's
     availableConversationListWidth); this only catches a width saved on a
     larger screen: sidebar plus a readable chat stay on screen. */
  max-width: max(300px, 100vw - 760px);
}

.rotta-chat-list-resizer {
  position: absolute;
  inset-block: 0;
  inset-inline-end: -7px;
  z-index: 30;
  display: flex;
  align-items: center;
  justify-content: center;
  width: 14px;
  cursor: col-resize;
  touch-action: none;
}

.rotta-chat-list-resizer__grip {
  width: 2px;
  height: 40px;
  border-radius: 999px;
  background: transparent;
  transition:
    background-color 120ms ease,
    height 120ms ease;
}

.rotta-chat-list-resizer:hover .rotta-chat-list-resizer__grip,
.rotta-chat-list-resizer:focus-visible .rotta-chat-list-resizer__grip {
  height: 56px;
  background: rgb(var(--brand));
}

:global(body.rotta-is-resizing-conversations) {
  cursor: col-resize;
  user-select: none;
}

@media (max-width: 767px) {
  .rotta-conversations-list {
    width: 100%;
    min-width: 0;
    max-width: none;
  }

  .rotta-chat-list-resizer {
    display: none;
  }
}

@media (min-width: 768px) and (max-width: 1023px) {
  .rotta-conversations-list {
    min-width: 0;
    flex-shrink: 1;
  }
}
</style>

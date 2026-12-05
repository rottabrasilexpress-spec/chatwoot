<script setup>
import { ref, computed, onMounted, onBeforeUnmount, watch } from 'vue';
import { provideSidebarContext, useSidebarResize } from './provider';
import { useAccount } from 'dashboard/composables/useAccount';
import { useConfig } from 'dashboard/composables/useConfig';
import { useKbd } from 'dashboard/composables/utils/useKbd';
import { useMapGetter } from 'dashboard/composables/store';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { vOnClickOutside } from '@vueuse/components';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { useWindowSize, useEventListener } from '@vueuse/core';
import { useRouter } from 'vue-router';

import Button from 'dashboard/components-next/button/Button.vue';
import SidebarGroup from './SidebarGroup.vue';
import SidebarProfileMenu from './SidebarProfileMenu.vue';
import SidebarChangelogCard from './SidebarChangelogCard.vue';
import SidebarChangelogButton from './SidebarChangelogButton.vue';
import SidebarAccountSwitcher from './SidebarAccountSwitcher.vue';
import Logo from 'next/icon/Logo.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import {
  SIDEBAR_LABEL_DEFINITIONS,
  findSidebarLabel,
} from '../../store/modules/labels';
import { canViewCalculator } from 'dashboard/routes/dashboard/settings/calculator/calculatorVisibility';
import { canViewGlobalAi } from 'dashboard/routes/dashboard/settings/globalAi/globalAiVisibility';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useRottaFollowUpAlerts } from 'dashboard/composables/useRottaFollowUpAlerts';

const props = defineProps({
  isMobileSidebarOpen: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits([
  'closeKeyShortcutModal',
  'openKeyShortcutModal',
  'showCreateAccountModal',
  'closeMobileSidebar',
]);

const { accountScopedRoute, currentAccount, isOnChatwootCloud } = useAccount();
const { isEnterprise } = useConfig();
const store = useStore();

// Calls run on the enterprise-only API (cloud runs enterprise); hide the entry
// on community so it doesn't lead to a dashboard/CTA the backend can't serve.
const isCallsAvailable = computed(
  () => isOnChatwootCloud.value || isEnterprise
);
const searchShortcut = useKbd([`$mod`, 'k']);
const router = useRouter();
const globalSearchTerm = ref('');
const globalSearchInput = ref(null);
const globalSearchCopy = {
  placeholder: 'Buscar cliente, telefone...',
  label: 'Buscar em todas as conversas por cliente, telefone ou mensagem',
  hint: 'Busca em todas as conversas: nome, telefone, e-mail ou texto da mensagem. Enter para pesquisar.',
};

// Sidebar search runs the global search directly: Enter opens the results
// for what was typed (clients, phone numbers, messages), not an empty page.
const submitGlobalSearch = () => {
  const q = globalSearchTerm.value.trim();
  router.push({ name: 'search', query: q ? { q } : {} });
  globalSearchTerm.value = '';
  globalSearchInput.value?.blur();
};
const { t } = useI18n();

const isACustomBrandedInstance = useMapGetter(
  'globalConfig/isACustomBrandedInstance'
);
const isRTL = useMapGetter('accounts/isRTL');

const { width: windowWidth } = useWindowSize();
const isMobile = computed(() => windowWidth.value < 768);

const accountId = useMapGetter('getCurrentAccountId');
const currentUserId = useMapGetter('getCurrentUserID');
const currentUser = useMapGetter('getCurrentUser');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const hasAdvancedAssignment = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.ADVANCED_ASSIGNMENT
  );
});

const hasConversationUnreadCounts = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
  );
});

const hasDataImport = computed(() => {
  return isFeatureEnabledonAccount.value(
    accountId.value,
    FEATURE_FLAGS.DATA_IMPORT
  );
});

const showCalculator = computed(() => {
  const settings = currentAccount.value?.settings || {};
  return canViewCalculator({
    shared: settings.rotta_calculator_shared,
    ownerId: settings.rotta_calculator_owner_id,
    currentUserId: currentUserId.value,
  });
});

const { isAdmin: isFollowUpAdmin } = useAdmin();
const { alertCount: followUpAlertCount } = useRottaFollowUpAlerts({
  enabled: isFollowUpAdmin,
});

const showGlobalAi = computed(() =>
  canViewGlobalAi({
    settings: currentAccount.value?.settings || {},
    currentUser: currentUser.value || {},
  })
);

const fetchConversationUnreadCounts = ([currentAccountId, isEnabled]) => {
  const isRottaAccount = Number(currentAccountId) === 1;
  if (!currentAccountId || (!isEnabled && !isRottaAccount)) return;

  store.dispatch('conversationUnreadCounts/get');
};

const fetchSidebarSortPreferences = ([currentAccountId, userId]) => {
  if (!currentAccountId || !userId) return;
  store.dispatch('sidebarSortPreferences/initialize');
};

const toggleShortcutModalFn = show => {
  if (show) {
    emit('openKeyShortcutModal');
  } else {
    emit('closeKeyShortcutModal');
  }
};

useSidebarKeyboardShortcuts(toggleShortcutModalFn);

const expandedItem = ref(null);

const setExpandedItem = name => {
  expandedItem.value = expandedItem.value === name ? null : name;
};

const {
  sidebarWidth,
  isCollapsed,
  setSidebarWidth,
  saveWidth,
  snapToCollapsed,
  snapToExpanded,
  COLLAPSED_THRESHOLD,
} = useSidebarResize();

// On mobile, sidebar is always expanded (flyout mode)
const isEffectivelyCollapsed = computed(
  () => !isMobile.value && isCollapsed.value
);

const sidebarToggleLabel = computed(() =>
  isEffectivelyCollapsed.value
    ? 'Expandir barra lateral'
    : 'Recolher barra lateral'
);
const sidebarToggleIcon = computed(() =>
  isEffectivelyCollapsed.value
    ? 'i-lucide-panel-left-open'
    : 'i-lucide-panel-left-close'
);

const toggleSidebar = () => {
  if (isMobile.value) return;
  if (isEffectivelyCollapsed.value) snapToExpanded();
  else snapToCollapsed();
};

// Resize handle logic
const isResizing = ref(false);
const startX = ref(0);
const startWidth = ref(0);

provideSidebarContext({
  expandedItem,
  setExpandedItem,
  isCollapsed: isEffectivelyCollapsed,
  sidebarWidth,
  isResizing,
});

// Get clientX from mouse or touch event
const getClientX = event =>
  event.touches ? event.touches[0].clientX : event.clientX;

const onResizeStart = event => {
  isResizing.value = true;
  startX.value = getClientX(event);
  startWidth.value = sidebarWidth.value;
  Object.assign(document.body.style, {
    cursor: 'col-resize',
    userSelect: 'none',
  });
  // Prevent default to avoid scrolling on touch
  event.preventDefault();
};

const onResizeMove = event => {
  if (!isResizing.value) return;

  const delta = isRTL.value
    ? startX.value - getClientX(event)
    : getClientX(event) - startX.value;
  setSidebarWidth(startWidth.value + delta);
};

const onResizeEnd = () => {
  if (!isResizing.value) return;

  isResizing.value = false;
  Object.assign(document.body.style, { cursor: '', userSelect: '' });

  // Snap to collapsed state if below threshold
  if (sidebarWidth.value < COLLAPSED_THRESHOLD) {
    snapToCollapsed();
  } else {
    saveWidth();
  }
};

const onResizeHandleDoubleClick = () => {
  if (isCollapsed.value) snapToExpanded();
  else snapToCollapsed();
};

// Support both mouse and touch events
useEventListener(document, 'mousemove', onResizeMove);
useEventListener(document, 'mouseup', onResizeEnd);
useEventListener(document, 'touchmove', onResizeMove, { passive: false });
useEventListener(document, 'touchend', onResizeEnd);

const allLabels = useMapGetter('labels/getLabels');
// Count refreshes replace the label array. Watch only the label catalog, not
// the array itself, or each successful refresh starts another network request.
const sidebarLabelCatalog = computed(() =>
  allLabels.value
    .map(label => `${label.id}:${label.title}`)
    .sort()
    .join('|')
);
const allUnreadCount = useMapGetter(
  'conversationUnreadCounts/getAllUnreadCount'
);
const getSidebarLabelCount = useMapGetter('labels/getSidebarLabelCount');
const archivedUnreadCount = useMapGetter(
  'conversationUnreadCounts/getArchivedUnreadCount'
);

const budgetLabelDefinition = SIDEBAR_LABEL_DEFINITIONS[0];
const caioAttentionLabelDefinition = SIDEBAR_LABEL_DEFINITIONS[1];
const contractIssuanceLabelDefinition = SIDEBAR_LABEL_DEFINITIONS[2];
const closedClientsLabelDefinition = SIDEBAR_LABEL_DEFINITIONS[3];
const finalizedLabelDefinition = SIDEBAR_LABEL_DEFINITIONS[4];

const getSidebarLabelTitle = definition =>
  findSidebarLabel(allLabels.value, definition)?.title ||
  definition.fallbackTitle;

const budgetLabelTitle = computed(() =>
  getSidebarLabelTitle(budgetLabelDefinition)
);
const caioAttentionLabelTitle = computed(() =>
  getSidebarLabelTitle(caioAttentionLabelDefinition)
);
const contractIssuanceLabelTitle = computed(() =>
  getSidebarLabelTitle(contractIssuanceLabelDefinition)
);
const closedClientsLabelTitle = computed(() =>
  getSidebarLabelTitle(closedClientsLabelDefinition)
);
const finalizedLabelTitle = computed(() =>
  getSidebarLabelTitle(finalizedLabelDefinition)
);

// Conversation events arrive in bursts (a message, its status, the label
// change); coalesce them into a single counts request.
const SIDEBAR_COUNTS_DEBOUNCE_MS = 1000;
// Label changes arrive over the websocket; the timer only reconciles drift.
const SIDEBAR_COUNTS_FALLBACK_MS = 60000;
let sidebarCountsDebounceTimer;
const refreshSidebarLabelCounts = () => {
  if (!accountId.value) return;
  clearTimeout(sidebarCountsDebounceTimer);
  sidebarCountsDebounceTimer = setTimeout(() => {
    sidebarCountsDebounceTimer = null;
    if (accountId.value) store.dispatch('labels/getSidebarCounts');
  }, SIDEBAR_COUNTS_DEBOUNCE_MS);
};

useEmitter('fetch_conversation_stats', refreshSidebarLabelCounts);
useEmitter('fetch_conversation_stats', () => {
  fetchConversationUnreadCounts([
    accountId.value,
    hasConversationUnreadCounts.value,
  ]);
});
useEmitter(BUS_EVENTS.ROTTA_FOLLOW_UP_REFRESH, refreshSidebarLabelCounts);
useEmitter(BUS_EVENTS.WEBSOCKET_RECONNECT_COMPLETED, refreshSidebarLabelCounts);

let sidebarLabelCountsRefreshTimer;

onMounted(() => {
  store.dispatch('labels/get', { forceNetwork: true });
  store.dispatch('notifications/unReadCount');
  store.dispatch('attributes/get');
  sidebarLabelCountsRefreshTimer = setInterval(
    refreshSidebarLabelCounts,
    SIDEBAR_COUNTS_FALLBACK_MS
  );
});

onBeforeUnmount(() => {
  if (sidebarLabelCountsRefreshTimer) {
    clearInterval(sidebarLabelCountsRefreshTimer);
  }
  clearTimeout(sidebarCountsDebounceTimer);
});

watch([accountId, hasConversationUnreadCounts], fetchConversationUnreadCounts, {
  immediate: true,
});

watch([accountId, currentUserId], fetchSidebarSortPreferences, {
  immediate: true,
});

watch(
  [accountId, sidebarLabelCatalog],
  ([currentAccountId, catalog]) => {
    if (!currentAccountId || !catalog) return;
    refreshSidebarLabelCounts();
  },
  { immediate: true }
);

const closeMobileSidebar = () => {
  if (!props.isMobileSidebarOpen) return;
  emit('closeMobileSidebar');
};

const newReportRoutes = () => [
  {
    name: 'Reports Agent',
    label: t('SIDEBAR.REPORTS_AGENT'),
    to: accountScopedRoute('agent_reports_index'),
    activeOn: ['agent_reports_show'],
  },
  {
    name: 'Reports Label',
    label: t('SIDEBAR.REPORTS_LABEL'),
    to: accountScopedRoute('label_reports_index'),
  },
  {
    name: 'Reports Inbox',
    label: t('SIDEBAR.REPORTS_INBOX'),
    to: accountScopedRoute('inbox_reports_index'),
    activeOn: ['inbox_reports_show'],
  },
];

const reportRoutes = computed(() => newReportRoutes());

// Screens Rotta does not use. They are only left out of the menu: routes,
// components and data stay intact, so removing a name here restores it.
const HIDDEN_MENU_ITEMS = new Set([
  'FollowingClients',
  'Calls',
  'Reports',
  'Calculator',
]);

const withoutHidden = items =>
  items
    .filter(item => !HIDDEN_MENU_ITEMS.has(item.name))
    .map(item =>
      item.children ? { ...item, children: withoutHidden(item.children) } : item
    );

const allMenuItems = computed(() => {
  return [
    {
      name: 'Conversation',
      label: 'Conversas',
      icon: 'i-lucide-message-circle',
      children: [
        {
          name: 'FollowingClients',
          label: 'Acompanhar clientes',
          icon: 'i-lucide-eye',
          to: accountScopedRoute('conversation_following_clients'),
          activeOn: ['conversation_following_clients'],
        },
        {
          name: 'All',
          label: 'Todas as conversas',
          description: 'Todas as conversas da caixa de entrada',
          icon: 'i-lucide-inbox',
          badgeCount: allUnreadCount.value,
          activeOn: ['inbox_conversation'],
          to: accountScopedRoute('home'),
        },
        {
          name: 'Unread',
          label: 'Não lidas',
          description: 'Só conversas com mensagens ainda não lidas',
          icon: 'i-lucide-mail-open',
          badgeCount: allUnreadCount.value,
          activeOn: ['conversation_unread', 'conversation_through_unread'],
          to: accountScopedRoute('conversation_unread'),
        },
        {
          name: 'UpcomingPickups',
          label: 'Próximas Mudanças',
          icon: 'i-lucide-truck',
          to: accountScopedRoute('rotta_upcoming_pickups'),
          activeOn: ['rotta_upcoming_pickups'],
        },
        {
          name: 'Archived',
          label: 'Arquivados',
          icon: 'i-lucide-archive',
          color: '#dc2626',
          activeOn: ['archived_conversations', 'archived_conversation'],
          to: accountScopedRoute('archived_conversations'),
          badgeCount: archivedUnreadCount.value,
        },
        {
          name: 'Budgets',
          label: 'Orçamentos',
          sectionLabel: 'Etapas do atendimento',
          icon: 'i-lucide-clipboard-list',
          color: budgetLabelDefinition.color,
          to: accountScopedRoute('label_conversations', {
            label: budgetLabelTitle.value,
          }),
          activeOn: ['label_conversations', 'conversations_through_label'],
          badgeCount: getSidebarLabelCount.value('budget'),
        },
        {
          name: 'CaioAttention',
          label: 'Caio Atenção',
          icon: 'i-lucide-bell-ring',
          color: caioAttentionLabelDefinition.color,
          to: accountScopedRoute('label_conversations', {
            label: caioAttentionLabelTitle.value,
          }),
          activeOn: ['label_conversations', 'conversations_through_label'],
          badgeCount: getSidebarLabelCount.value('caioAttention'),
        },
        {
          name: 'ContractIssuance',
          label: 'Emitir Contrato',
          icon: 'i-lucide-file-signature',
          color: contractIssuanceLabelDefinition.color,
          to: accountScopedRoute('label_conversations', {
            label: contractIssuanceLabelTitle.value,
          }),
          activeOn: ['label_conversations', 'conversations_through_label'],
          badgeCount: getSidebarLabelCount.value('contractIssuance'),
        },
        {
          name: 'ClosedClients',
          label: 'Clientes Fechados',
          icon: 'i-lucide-badge-check',
          color: closedClientsLabelDefinition.color,
          to: accountScopedRoute('label_conversations', {
            label: closedClientsLabelTitle.value,
          }),
          activeOn: ['label_conversations', 'conversations_through_label'],
          badgeCount: getSidebarLabelCount.value('closedClients'),
        },
        {
          name: 'Finalized',
          label: 'Finalizados',
          icon: 'i-lucide-circle-check-big',
          color: finalizedLabelDefinition.color,
          to: accountScopedRoute('label_conversations', {
            label: finalizedLabelTitle.value,
          }),
          activeOn: ['label_conversations', 'conversations_through_label'],
          badgeCount: getSidebarLabelCount.value('finalized'),
        },
      ],
    },
    {
      name: 'Follow-up',
      label: 'Follow-up',
      icon: 'i-lucide-clock-3',
      to: accountScopedRoute('rotta_follow_up'),
      activeOn: ['rotta_follow_up'],
      alertCount: followUpAlertCount.value,
    },
    {
      name: 'Labels',
      label: 'Etiquetas',
      icon: 'i-lucide-tags',
      to: accountScopedRoute('labels_list'),
      activeOn: ['labels_list', 'labels_wrapper'],
    },
    ...(showGlobalAi.value
      ? [
          {
            name: 'GlobalAi',
            label: 'Pergunte para IA',
            icon: 'i-lucide-sparkles',
            to: accountScopedRoute('global_ai_assistant'),
            activeOn: ['global_ai_assistant'],
          },
        ]
      : []),
    ...(isCallsAvailable.value
      ? [
          {
            name: 'Calls',
            label: t('SIDEBAR.CALLS'),
            icon: 'i-lucide-phone',
            to: accountScopedRoute('calls_dashboard_index'),
            activeOn: ['calls_dashboard_index'],
          },
        ]
      : []),
    {
      name: 'Companies',
      label: t('SIDEBAR.COMPANIES'),
      icon: 'i-lucide-building-2',
      children: [
        {
          name: 'All Companies',
          label: t('SIDEBAR.ALL_COMPANIES'),
          to: accountScopedRoute(
            'companies_dashboard_index',
            {},
            { page: 1, search: undefined }
          ),
          activeOn: ['companies_dashboard_index', 'companies_dashboard_show'],
        },
      ],
    },
    {
      name: 'Reports',
      label: t('SIDEBAR.REPORTS'),
      icon: 'i-lucide-chart-spline',
      children: [
        {
          name: 'Report Overview',
          label: t('SIDEBAR.REPORTS_OVERVIEW'),
          to: accountScopedRoute('account_overview_reports'),
        },
        {
          name: 'Report Conversation',
          label: t('SIDEBAR.REPORTS_CONVERSATION'),
          to: accountScopedRoute('conversation_reports'),
        },
        ...reportRoutes.value,
      ],
    },
    ...(showCalculator.value
      ? [
          {
            name: 'Calculator',
            label: t('SIDEBAR.CALCULATOR'),
            icon: 'i-lucide-calculator',
            to: accountScopedRoute('calculator_index'),
            activeOn: ['calculator_index'],
          },
        ]
      : []),
    {
      name: 'Settings',
      label: t('SIDEBAR.SETTINGS'),
      icon: 'i-lucide-bolt',
      children: [
        {
          name: 'Settings Account Settings',
          label: t('SIDEBAR.ACCOUNT_SETTINGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('general_settings_index'),
        },
        // {
        //   name: 'Settings Captain',
        //   label: t('SIDEBAR.CAPTAIN_AI'),
        //   icon: 'i-woot-captain',
        //   to: accountScopedRoute('captain_settings_index'),
        // },
        {
          name: 'Settings Agents',
          label: t('SIDEBAR.AGENTS'),
          icon: 'i-lucide-square-user',
          to: accountScopedRoute('agent_list'),
        },
        ...(hasAdvancedAssignment.value
          ? [
              {
                name: 'Settings Agent Assignment',
                label: t('SIDEBAR.AGENT_ASSIGNMENT'),
                icon: 'i-lucide-user-cog',
                activeOn: [
                  'assignment_policy_index',
                  'agent_assignment_policy_index',
                  'agent_assignment_policy_create',
                  'agent_assignment_policy_edit',
                  'agent_capacity_policy_index',
                  'agent_capacity_policy_create',
                  'agent_capacity_policy_edit',
                ],
                to: accountScopedRoute('assignment_policy_index'),
              },
            ]
          : []),
        {
          name: 'Settings Inboxes',
          label: t('SIDEBAR.INBOXES'),
          icon: 'i-lucide-inbox',
          activeOn: [
            'settings_inbox_list',
            'settings_inbox_show',
            'settings_inbox_new',
            'settings_inbox_finish',
            'settings_inboxes_page_channel',
            'settings_inboxes_add_agents',
          ],
          to: accountScopedRoute('settings_inbox_list'),
        },
        {
          name: 'Settings Labels',
          label: t('SIDEBAR.LABELS'),
          icon: 'i-lucide-tags',
          to: accountScopedRoute('labels_list'),
        },
        {
          name: 'Settings Integrations',
          label: t('SIDEBAR.INTEGRATIONS'),
          icon: 'i-lucide-blocks',
          to: accountScopedRoute('settings_applications'),
        },
        ...(hasDataImport.value
          ? [
              {
                name: 'Settings Data',
                label: t('SIDEBAR.DATA'),
                icon: 'i-lucide-database',
                to: accountScopedRoute('settings_data_imports'),
              },
            ]
          : []),
        {
          name: 'Settings Audit Logs',
          label: t('SIDEBAR.AUDIT_LOGS'),
          icon: 'i-lucide-briefcase',
          to: accountScopedRoute('auditlogs_list'),
        },
        {
          name: 'Settings Billing',
          label: t('SIDEBAR.BILLING'),
          icon: 'i-lucide-credit-card',
          to: accountScopedRoute('billing_settings_index'),
        },
      ],
    },
  ];
});

const menuItems = computed(() => withoutHidden(allMenuItems.value));
</script>

<template>
  <aside
    v-on-click-outside="[
      closeMobileSidebar,
      {
        ignore: [
          '#mobile-sidebar-launcher',
          '[data-popover-content]',
          '[data-popover-backdrop]',
        ],
      },
    ]"
    class="bg-n-background flex flex-col text-sm pb-px fixed top-0 ltr:left-0 rtl:right-0 h-full z-40 w-[200px] md:w-auto md:relative md:flex-shrink-0 md:ltr:translate-x-0 md:rtl:translate-x-0 ltr:border-r rtl:border-l border-n-weak"
    :class="[
      {
        'shadow-[0_0_0_100vmax_rgb(0_0_0/0.35)] md:shadow-none':
          isMobileSidebarOpen,
        'ltr:-translate-x-full rtl:translate-x-full': !isMobileSidebarOpen,
        'transition-transform duration-200 ease-out md:transition-[width]':
          !isResizing,
      },
    ]"
    :style="isMobile ? undefined : { width: `${sidebarWidth}px` }"
  >
    <section
      class="grid"
      :class="isEffectivelyCollapsed ? 'mt-3 mb-6 gap-4' : 'mt-1 mb-4 gap-2'"
    >
      <div
        class="flex gap-2 items-center min-w-0"
        :class="{
          'justify-center px-1': isEffectivelyCollapsed,
          'px-2': !isEffectivelyCollapsed,
        }"
      >
        <template v-if="isEffectivelyCollapsed">
          <SidebarAccountSwitcher
            is-collapsed
            @show-create-account-modal="emit('showCreateAccountModal')"
          />
        </template>
        <template v-else>
          <div class="grid flex-shrink-0 place-content-center size-6">
            <Logo class="size-4" />
          </div>
          <div class="flex-shrink-0 w-px h-3 bg-n-strong" />
          <SidebarAccountSwitcher
            class="flex-grow -mx-1 min-w-0"
            @show-create-account-modal="emit('showCreateAccountModal')"
          />
        </template>
      </div>
      <div
        class="flex gap-2"
        :class="isEffectivelyCollapsed ? 'flex-col items-center' : 'px-2'"
      >
        <form
          v-if="!isEffectivelyCollapsed"
          class="rotta-sidebar-search"
          role="search"
          @submit.prevent="submitGlobalSearch"
        >
          <span
            class="flex-shrink-0 i-lucide-search size-4 text-n-slate-10"
            aria-hidden="true"
          />
          <input
            ref="globalSearchInput"
            v-model="globalSearchTerm"
            type="search"
            autocomplete="off"
            class="rotta-sidebar-search__input"
            :placeholder="globalSearchCopy.placeholder"
            :aria-label="globalSearchCopy.label"
            :title="globalSearchCopy.hint"
            @keydown.esc="globalSearchTerm = ''"
          />
          <kbd class="rotta-sidebar-search__kbd" aria-hidden="true">
            {{ searchShortcut }}
          </kbd>
        </form>
        <RouterLink
          v-else
          :to="{ name: 'search' }"
          class="flex items-center justify-center size-8 rounded-lg outline outline-1 outline-n-weak bg-n-button-color transition-all duration-100 ease-out hover:bg-n-alpha-2 dark:hover:bg-n-slate-9/30"
          :title="t('COMBOBOX.SEARCH_PLACEHOLDER')"
        >
          <span class="i-lucide-search size-4 text-n-slate-11" />
        </RouterLink>
        <ComposeConversation align="start">
          <template #trigger="{ isOpen }">
            <Button
              icon="i-lucide-pen-line"
              color="slate"
              size="sm"
              class="dark:hover:!bg-n-slate-9/30"
              :class="[
                isEffectivelyCollapsed
                  ? '!size-8 !outline-n-weak !text-n-slate-11'
                  : '!h-7 !outline-n-weak !text-n-slate-11',
                { '!bg-n-alpha-2 dark:!bg-n-slate-9/30': isOpen },
              ]"
            />
          </template>
        </ComposeConversation>
      </div>
    </section>
    <nav
      class="grid overflow-y-scroll flex-grow gap-2 pb-5 no-scrollbar min-w-0"
      :class="isEffectivelyCollapsed ? 'px-1' : 'px-2'"
    >
      <ul
        class="flex flex-col gap-1 m-0 list-none min-w-0"
        :class="{ 'items-center': isEffectivelyCollapsed }"
      >
        <SidebarGroup
          v-for="item in menuItems"
          :key="item.name"
          v-bind="item"
        />
      </ul>
    </nav>
    <section
      class="flex relative flex-col flex-shrink-0 gap-1 justify-between items-center"
    >
      <div
        class="pointer-events-none absolute inset-x-0 -top-[1.938rem] h-8 bg-gradient-to-t from-n-background to-transparent"
      />
      <SidebarChangelogCard
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          !isEffectivelyCollapsed
        "
      />
      <SidebarChangelogButton
        v-if="
          isOnChatwootCloud &&
          !isACustomBrandedInstance &&
          isEffectivelyCollapsed
        "
      />
      <div
        class="px-1 py-1.5 flex-shrink-0 flex w-full z-50 gap-2 items-center border-t border-n-weak shadow-[0px_-2px_4px_0px_rgba(27,28,29,0.02)]"
        :class="isEffectivelyCollapsed ? 'justify-center' : 'justify-between'"
      >
        <SidebarProfileMenu
          :is-collapsed="isEffectivelyCollapsed"
          @open-key-shortcut-modal="emit('openKeyShortcutModal')"
        />
      </div>
    </section>
    <button
      v-if="!isMobile"
      type="button"
      class="rotta-sidebar-toggle"
      data-testid="sidebar-toggle"
      :aria-label="sidebarToggleLabel"
      :aria-expanded="!isEffectivelyCollapsed"
      :title="sidebarToggleLabel"
      @click="toggleSidebar"
    >
      <span :class="sidebarToggleIcon" aria-hidden="true" />
    </button>
    <!-- Resize Handle (desktop only) -->
    <div
      class="hidden md:block absolute top-0 h-full w-1 cursor-col-resize z-40 ltr:right-0 rtl:left-0 group"
      @mousedown="onResizeStart"
      @touchstart="onResizeStart"
      @dblclick="onResizeHandleDoubleClick"
    >
      <div
        class="absolute top-0 h-full w-px ltr:right-0 rtl:left-0 bg-transparent group-hover:bg-n-brand transition-colors"
        :class="{ 'bg-n-brand': isResizing }"
      />
    </div>
  </aside>
</template>

<style scoped>
.rotta-sidebar-search {
  display: flex;
  flex: 1;
  align-items: center;
  gap: 0.5rem;
  min-width: 0;
  height: 2.25rem;
  padding: 0 0.5rem 0 0.75rem;
  border-radius: 12px;
  border: 1px solid rgb(var(--slate-5));
  @apply bg-n-solid-1;
  transition:
    border-color 120ms ease,
    box-shadow 120ms ease;
}

.rotta-sidebar-search:hover {
  border-color: rgb(var(--slate-7));
}

.rotta-sidebar-search:focus-within {
  border-color: #2781f6;
  box-shadow: 0 0 0 3px rgb(39 129 246 / 0.16);
}

.rotta-sidebar-search__input {
  flex: 1;
  min-width: 0;
  height: 100% !important;
  margin: 0 !important;
  padding: 0 !important;
  border: 0 !important;
  outline: none;
  box-shadow: none !important;
  background: transparent !important;
  font-size: 0.8125rem;
  @apply text-n-slate-12 placeholder:text-n-slate-10;
}

.rotta-sidebar-search__input::-webkit-search-cancel-button {
  display: none;
}

.rotta-sidebar-search__kbd {
  flex-shrink: 0;
  padding: 0.0625rem 0.375rem;
  border-radius: 6px;
  font-family: inherit;
  font-size: 0.625rem;
  line-height: 1rem;
  white-space: nowrap;
  border: 1px solid rgb(var(--slate-5));
  @apply text-n-slate-10 bg-n-slate-2;
}

.rotta-sidebar-search:focus-within .rotta-sidebar-search__kbd {
  display: none;
}

.rotta-sidebar-toggle {
  position: absolute;
  inset-block-start: 4.35rem;
  inset-inline-end: -0.75rem;
  z-index: 45;
  display: grid;
  width: 1.5rem;
  height: 1.5rem;
  place-items: center;
  @apply text-n-slate-11 bg-n-surface-1 border border-n-weak;
  border-radius: 999px;
  box-shadow: 0 2px 8px rgb(15 23 42 / 12%);
  transition:
    color 120ms ease,
    background-color 120ms ease,
    box-shadow 120ms ease;
}

.rotta-sidebar-toggle:hover {
  @apply text-n-slate-12 bg-n-alpha-2;
  box-shadow: 0 3px 10px rgb(15 23 42 / 16%);
}

.rotta-sidebar-toggle:focus-visible {
  outline: 2px solid rgb(var(--blue-9));
  outline-offset: 2px;
}

.rotta-sidebar-toggle > span {
  width: 0.875rem;
  height: 0.875rem;
}

@media (max-width: 767px) {
  .rotta-sidebar-toggle {
    display: none;
  }
}
</style>

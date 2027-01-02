<script setup>
import { ref, computed, h, onMounted, onBeforeUnmount, watch } from 'vue';
import { provideSidebarContext, useSidebarResize } from './provider';
import { useAccount } from 'dashboard/composables/useAccount';
import { useConfig } from 'dashboard/composables/useConfig';
import { useMapGetter } from 'dashboard/composables/store';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { vOnClickOutside } from '@vueuse/components';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { useWindowSize, useEventListener } from '@vueuse/core';

import Button from 'dashboard/components-next/button/Button.vue';
import SidebarGroup from './SidebarGroup.vue';
import SidebarProfileMenu from './SidebarProfileMenu.vue';
import RottaAppButton from './RottaAppButton.vue';
import RottaCredits from './RottaCredits.vue';
import { isAgent } from 'dashboard/helper/rottaTeam';
import RottaNewsButton from './RottaNewsButton.vue';
import RottaReportButton from './RottaReportButton.vue';
import RottaTeamButton from './RottaTeamButton.vue';
import RottaThemePicker from './RottaThemePicker.vue';
import RottaTrainingButton from './RottaTrainingButton.vue';
import WhatsAppAppIcon from './WhatsAppAppIcon.vue';
import CalendarAppIcon from './CalendarAppIcon.vue';
import SidebarChangelogCard from './SidebarChangelogCard.vue';
import SidebarChangelogButton from './SidebarChangelogButton.vue';
import SidebarAccountSwitcher from './SidebarAccountSwitcher.vue';
import Logo from 'next/icon/Logo.vue';
import RottaGlobalSearch from './RottaGlobalSearch.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import {
  SIDEBAR_LABEL_DEFINITIONS,
  findSidebarLabel,
} from '../../store/modules/labels';
import { canViewCalculator } from 'dashboard/routes/dashboard/settings/calculator/calculatorVisibility';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useRottaFollowUpAlerts } from 'dashboard/composables/useRottaFollowUpAlerts';
import { useRottaCalendarAlerts } from 'dashboard/composables/useRottaCalendarAlerts';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';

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
const { t } = useI18n();
const { theme: colorTheme } = useRottaTheme();

const isACustomBrandedInstance = useMapGetter(
  'globalConfig/isACustomBrandedInstance'
);
const isRTL = useMapGetter('accounts/isRTL');

const { width: windowWidth } = useWindowSize();
const isMobile = computed(() => windowWidth.value < 768);

const accountId = useMapGetter('getCurrentAccountId');
const currentUserId = useMapGetter('getCurrentUserID');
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

// Helpers still to be hired for the next days.
const { waiting: calendarAlertCount } = useRottaCalendarAlerts(accountId);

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

// Only for who leads (see Rotta::Team::Access).
const LEADS_MENU_ITEMS = new Set(['Follow-up', 'Gmail', 'Settings']);

const withoutHidden = items =>
  items
    .filter(
      item =>
        !HIDDEN_MENU_ITEMS.has(item.name) &&
        !(isAgent() && LEADS_MENU_ITEMS.has(item.name))
    )
    .map(item =>
      item.children ? { ...item, children: withoutHidden(item.children) } : item
    );

const allMenuItems = computed(() => {
  return [
    {
      name: 'Conversation',
      label: 'Conversas',
      icon: h(WhatsAppAppIcon),
      // The header itself is "all conversations"; the arrow folds the stages.
      to: accountScopedRoute('home'),
      activeOn: ['inbox_conversation'],
      badgeCount: allUnreadCount.value,
      children: [
        {
          name: 'FollowingClients',
          label: 'Acompanhar clientes',
          icon: 'i-ph-eye-fill',
          color: '#30a8c4',
          to: accountScopedRoute('conversation_following_clients'),
          activeOn: ['conversation_following_clients'],
        },
        {
          name: 'Archived',
          label: 'Arquivados',
          description:
            'Conversas arquivadas: recusas e clientes que pararam de responder',
          icon: 'i-ph-trash-fill',
          color: '#8e8e93',
          activeOn: ['archived_conversations', 'archived_conversation'],
          to: accountScopedRoute('archived_conversations'),
          badgeCount: archivedUnreadCount.value,
        },
        {
          name: 'Budgets',
          label: 'Orçamentos',
          sectionLabel: 'Etapas do atendimento',
          description: 'Já receberam o orçamento e estão decidindo',
          icon: 'i-ph-receipt-fill',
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
          description: 'Precisam de atendimento humano do Caio',
          icon: 'i-ph-headset-fill',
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
          description: 'Fecharam: falta emitir e enviar o contrato',
          icon: 'i-ph-signature-bold',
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
          description: 'Contrato fechado, mudança agendada',
          icon: 'i-ph-handshake-fill',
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
          description: 'Mudança concluída e entregue',
          icon: 'i-ph-flag-checkered-fill',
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
    {
      name: 'RottaCalendar',
      label: 'Calendário',
      icon: h(CalendarAppIcon),
      to: accountScopedRoute('rotta_calendar'),
      activeOn: ['rotta_calendar'],
      alertCount: calendarAlertCount.value,
    },
    {
      name: 'RouteMap',
      label: 'Mapa',
      icon: 'rotta-icon-gmaps',
      to: accountScopedRoute('rotta_route_map'),
      activeOn: ['rotta_route_map'],
    },
    {
      name: 'Gmail',
      label: 'Gmail',
      icon: 'rotta-icon-gmail',
      to: accountScopedRoute('rotta_gmail'),
      activeOn: ['rotta_gmail'],
    },
    {
      name: 'QuotePdf',
      label: 'PDF',
      icon: 'i-lucide-file-text',
      to: accountScopedRoute('rotta_quote_pdf'),
      activeOn: ['rotta_quote_pdf'],
    },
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
        // A dark menu on a light page: everything in it takes its dark look.
        dark: colorTheme.darkSidebar,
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
        <RottaGlobalSearch
          v-if="!isEffectivelyCollapsed"
          :account-id="accountId"
        />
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
        class="flex flex-col w-full pb-1"
        :class="isEffectivelyCollapsed ? 'items-center px-1' : 'px-2'"
      >
        <RottaTrainingButton
          :is-collapsed="isEffectivelyCollapsed"
          @opened="closeMobileSidebar"
        />
        <RottaNewsButton
          :is-collapsed="isEffectivelyCollapsed"
          @opened="closeMobileSidebar"
        />
        <RottaAppButton
          :is-collapsed="isEffectivelyCollapsed"
          @opened="closeMobileSidebar"
        />
        <RottaTeamButton
          :is-collapsed="isEffectivelyCollapsed"
          @opened="closeMobileSidebar"
        />
        <RottaReportButton
          :is-collapsed="isEffectivelyCollapsed"
          @opened="closeMobileSidebar"
        />
        <RottaCredits
          v-if="!isAgent()"
          :is-collapsed="isEffectivelyCollapsed"
          :is-mobile="isMobile"
          :is-menu-open="isMobileSidebarOpen"
        />
        <RottaThemePicker
          :is-collapsed="isEffectivelyCollapsed"
          :is-mobile="isMobile"
          :is-menu-open="isMobileSidebarOpen"
        />
      </div>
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

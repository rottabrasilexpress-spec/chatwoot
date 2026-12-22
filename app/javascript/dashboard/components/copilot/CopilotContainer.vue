<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import Copilot from 'dashboard/components-next/copilot/Copilot.vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useConfig } from 'dashboard/composables/useConfig';
import { useWindowSize } from '@vueuse/core';
import { vOnClickOutside } from '@vueuse/components';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import wootConstants from 'dashboard/constants/globals';
import { MESSAGE_TYPE } from 'shared/constants/messages';

defineProps({
  conversationInboxType: {
    type: String,
    default: '',
  },
});

const store = useStore();
const { uiSettings, updateUISettings } = useUISettings();
const { isEnterprise } = useConfig();
const { width: windowWidth } = useWindowSize();

const currentUser = useMapGetter('getCurrentUser');
const assistants = useMapGetter('captainAssistants/getRecords');
const uiFlags = useMapGetter('captainAssistants/getUIFlags');
const inboxAssistant = useMapGetter('getCopilotAssistant');
const currentChat = useMapGetter('getSelectedChat');
const lastPublicMessage = useMapGetter('getLastEmailInSelectedChat');

const currentConversationId = computed(() => {
  const routeMatch = window.location.pathname.match(/\/conversations\/(\d+)/);
  const conversation = currentChat.value;
  return routeMatch
    ? Number(routeMatch[1])
    : (conversation?.display_id ?? conversation?.id ?? null);
});

const canSuggestReply = computed(
  () => lastPublicMessage.value?.message_type === MESSAGE_TYPE.INCOMING
);

const isSmallScreen = computed(
  () => windowWidth.value < wootConstants.SMALL_SCREEN_BREAKPOINT
);

// The open flag is a server-side UI setting shared by every device. On a
// phone the panel covers the whole page, so only show it there once the
// agent opens it in this tab, not because a desktop session left it open.
const openedInThisTab = ref(false);
watch(
  () => uiSettings.value?.is_copilot_panel_open,
  (isOpen, wasOpen) => {
    if (!isOpen) openedInThisTab.value = false;
    else if (wasOpen === false) openedInThisTab.value = true;
  }
);

const selectedCopilotThreadId = ref(null);
const messages = computed(() =>
  store.getters['copilotMessages/getMessagesByThreadId'](
    selectedCopilotThreadId.value
  )
);

const currentAccountId = useMapGetter('getCurrentAccountId');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const captainTasksEnabled = computed(() =>
  isFeatureEnabledonAccount.value(
    currentAccountId.value,
    FEATURE_FLAGS.CAPTAIN_TASKS
  )
);

const selectedAssistantId = ref(null);

const activeAssistant = computed(() => {
  const preferredId = uiSettings.value.preferred_captain_assistant_id;

  // If the user has selected a specific assistant, it takes first preference for Copilot.
  if (preferredId) {
    const preferredAssistant = assistants.value.find(a => a.id === preferredId);
    // Return the preferred assistant if found, otherwise continue to next cases
    if (preferredAssistant) return preferredAssistant;
  }

  // If the above is not available, the assistant connected to the inbox takes preference.
  if (inboxAssistant.value) {
    const inboxMatchedAssistant = assistants.value.find(
      a => a.id === inboxAssistant.value.id
    );
    if (inboxMatchedAssistant) return inboxMatchedAssistant;
  }
  // If neither of the above is available, the first assistant in the account takes preference.
  return assistants.value[0];
});

const closeCopilotPanel = () => {
  if (isSmallScreen.value && uiSettings.value?.is_copilot_panel_open) {
    updateUISettings({
      is_contact_sidebar_open: false,
      is_copilot_panel_open: false,
    });
  }
};

const setAssistant = async assistant => {
  selectedAssistantId.value = assistant.id;
  await updateUISettings({
    preferred_captain_assistant_id: assistant.id,
  });
};

const shouldShowCopilotPanel = computed(() => {
  const isCaptainEnabled = isFeatureEnabledonAccount.value(
    currentAccountId.value,
    FEATURE_FLAGS.CAPTAIN
  );
  const { is_copilot_panel_open: isCopilotPanelOpen } = uiSettings.value;
  const canUseCopilotPanel =
    isEnterprise || isCaptainEnabled || captainTasksEnabled.value;
  return (
    canUseCopilotPanel &&
    isCopilotPanelOpen &&
    // Left on by versions where "Pergunte para IA" lived in this panel.
    !uiSettings.value.is_conversation_ai_open &&
    !uiFlags.value.fetchingList &&
    (!isSmallScreen.value || openedInThisTab.value)
  );
});

const handleReset = () => {
  selectedCopilotThreadId.value = null;
};

watch([currentAccountId, currentConversationId], handleReset);

const sendMessage = async payload => {
  const message = typeof payload === 'string' ? payload : payload.message;
  const requestType =
    typeof payload === 'string' ? undefined : payload.requestType;
  const assistantId = activeAssistant.value?.id;
  const conversationId = currentConversationId.value;
  const params = {
    ...(assistantId && { assistant_id: assistantId }),
    conversation_id: conversationId,
    message,
  };

  try {
    if (selectedCopilotThreadId.value) {
      await store.dispatch('copilotMessages/create', {
        threadId: selectedCopilotThreadId.value,
        ...params,
      });
      return;
    }
    const thread = await store.dispatch('copilotThreads/create', {
      ...params,
      ...(requestType && { request_type: requestType }),
    });
    if (conversationId === currentConversationId.value)
      selectedCopilotThreadId.value = thread.id;
  } catch (error) {
    useAlert(error.message);
  }
};

onMounted(() => {
  if (isEnterprise || captainTasksEnabled.value) {
    store.dispatch('captainAssistants/get');
  }
});
</script>

<template>
  <div
    v-if="shouldShowCopilotPanel"
    v-on-click-outside="closeCopilotPanel"
    class="bg-n-surface-2 h-full overflow-hidden flex flex-col fixed top-0 ltr:right-0 rtl:left-0 z-40 w-full max-w-sm md:relative md:w-[320px] md:min-w-[320px] 2xl:min-w-[360px] 2xl:w-[360px] ltr:border-l rtl:border-r border-n-weak shadow-lg md:shadow-none"
  >
    <Copilot
      :messages="messages"
      :support-agent="currentUser"
      :conversation-inbox-type="conversationInboxType"
      :assistants="assistants"
      :active-assistant="activeAssistant"
      :can-suggest-reply="canSuggestReply"
      @set-assistant="setAssistant"
      @send-message="sendMessage"
      @reset="handleReset"
    />
  </div>
  <template v-else />
</template>

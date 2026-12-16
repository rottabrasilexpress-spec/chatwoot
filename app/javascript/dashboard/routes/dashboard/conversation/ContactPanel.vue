<script setup>
import { computed, watch, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  useMapGetter,
  useFunctionGetter,
  useStore,
} from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

import AccordionItem from 'dashboard/components/Accordion/AccordionItem.vue';
import ContactConversations from './ContactConversations.vue';
import ConversationAction from './ConversationAction.vue';
import ConversationParticipant from './ConversationParticipant.vue';
import ContactInfo from './contact/ContactInfo.vue';
import RottaContactProfile from './contact/RottaContactProfile.vue';
import HubTrailPanel from 'dashboard/components-next/RottaHub/HubTrailPanel.vue';
import RottaFollowUpProfile from './contact/RottaFollowUpProfile.vue';
import RottaCaioAttentionCard from './contact/RottaCaioAttentionCard.vue';
import ContactNotes from './contact/ContactNotes.vue';
import ConversationInfo from './ConversationInfo.vue';
import CustomAttributes from './customAttributes/CustomAttributes.vue';
import SharedFiles from './SharedFiles.vue';
import Draggable from 'vuedraggable';
import MacrosList from './Macros/List.vue';
import ShopifyOrdersList from 'dashboard/components/widgets/conversation/ShopifyOrdersList.vue';
import SidebarActionsHeader from 'dashboard/components-next/SidebarActionsHeader.vue';
import LinearIssuesList from 'dashboard/components/widgets/conversation/linear/IssuesList.vue';
import LinearSetupCTA from 'dashboard/components/widgets/conversation/linear/LinearSetupCTA.vue';

const props = defineProps({
  conversationId: {
    type: [Number, String],
    required: true,
  },
  inboxId: {
    type: Number,
    default: undefined,
  },
  // 'side' is the panel beside the chat, 'window' the large contact window.
  layout: {
    type: String,
    default: 'side',
  },
});

const HIDDEN_CONTACT_SIDEBAR_ITEMS = [
  'conversation_actions',
  'macros',
  'conversation_info',
  'contact_attributes',
  'contact_notes',
  'previous_conversation',
  'conversation_participants',
];

const {
  updateUISettings,
  isContactSidebarItemOpen,
  conversationSidebarItemsOrder,
  toggleSidebarUIState,
} = useUISettings();

const dragging = ref(false);
const conversationSidebarItems = ref([]);

const shopifyIntegration = useFunctionGetter(
  'integrations/getIntegration',
  'shopify'
);

const isShopifyFeatureEnabled = computed(
  () => shopifyIntegration.value.enabled
);

const { isCloudFeatureEnabled } = useAccount();

const isLinearFeatureEnabled = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.LINEAR)
);

const linearIntegration = useFunctionGetter(
  'integrations/getIntegration',
  'linear'
);

const isLinearClientIdConfigured = computed(() => {
  return !!linearIntegration.value?.id;
});

const isLinearConnected = computed(
  () => linearIntegration.value?.enabled || false
);

const store = useStore();
const currentChat = useMapGetter('getSelectedChat');
const conversationId = computed(() => props.conversationId);
const conversationMetadataGetter = useMapGetter(
  'conversationMetadata/getConversationMetadata'
);
const currentConversationMetaData = computed(() =>
  conversationMetadataGetter.value(conversationId.value)
);
const conversationAdditionalAttributes = computed(
  () => currentConversationMetaData.value.additional_attributes || {}
);

const channelType = computed(() => currentChat.value.meta?.channel);

const contactGetter = useMapGetter('contacts/getContact');
const contactId = computed(() => currentChat.value.meta?.sender?.id);
const contact = computed(() => contactGetter.value(contactId.value));
const contactAdditionalAttributes = computed(
  () => contact.value.additional_attributes || {}
);

const getContactDetails = () => {
  if (contactId.value) {
    store.dispatch('contacts/show', { id: contactId.value });
  }
};

watch(contactId, (newContactId, prevContactId) => {
  if (newContactId && newContactId !== prevContactId) {
    getContactDetails();
  }
});

const onDragEnd = () => {
  dragging.value = false;
  updateUISettings({
    conversation_sidebar_items_order: conversationSidebarItems.value,
  });
};

const { t } = useI18n();
// The side panel can go back to the large contact window.
const sideButtons = computed(() => [
  {
    key: 'open-window',
    icon: 'i-lucide-app-window',
    tooltip: t('CONVERSATION.SIDEBAR.OPEN_WINDOW'),
  },
]);
const onSideButton = key => {
  if (key === 'open-window') updateUISettings({ rotta_contact_mode: 'window' });
};

const closeContactPanel = () => {
  updateUISettings({
    is_contact_sidebar_open: false,
    is_copilot_panel_open: false,
  });
};

onMounted(() => {
  conversationSidebarItems.value = conversationSidebarItemsOrder.value;
  getContactDetails();
  store.dispatch('attributes/get', 0);
  // Load integrations to ensure linear integration state is available
  store.dispatch('integrations/get', 'linear');
});
</script>

<template>
  <div class="w-full" :class="`rotta-contact-panel--${layout}`">
    <SidebarActionsHeader
      v-if="layout === 'side'"
      :title="$t('CONVERSATION.SIDEBAR.CONTACT')"
      :buttons="sideButtons"
      @click="onSideButton"
      @close="closeContactPanel"
    />
    <div class="rotta-contact-panel__grid">
      <div class="rotta-contact-panel__main">
        <ContactInfo :contact="contact" :channel-type="channelType" />
        <RottaCaioAttentionCard
          :labels="currentChat.labels || []"
          :attributes="
            currentChat.additional_attributes ||
            conversationAdditionalAttributes
          "
        />
        <HubTrailPanel :contact="contact" :conversation-id="conversationId" />
      </div>
      <div class="rotta-contact-panel__details">
        <RottaContactProfile
          :contact="contact"
          :conversation-id="conversationId"
        />
        <RottaFollowUpProfile :conversation-id="conversationId" />
        <div class="px-2 pb-8 list-group">
          <Draggable
            :list="conversationSidebarItems"
            animation="200"
            ghost-class="ghost"
            handle=".drag-handle"
            item-key="name"
            class="flex flex-col gap-3"
            @start="dragging = true"
            @end="onDragEnd"
          >
            <template #item="{ element }">
              <div
                v-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'conversation_actions'
                "
                class="conversation--actions"
              >
                <AccordionItem
                  :title="
                    $t('CONVERSATION_SIDEBAR.ACCORDION.CONVERSATION_ACTIONS')
                  "
                  :is-open="isContactSidebarItemOpen('is_conv_actions_open')"
                  @toggle="
                    value => toggleSidebarUIState('is_conv_actions_open', value)
                  "
                >
                  <ConversationAction
                    :conversation-id="conversationId"
                    :inbox-id="inboxId"
                  />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'conversation_participants'
                "
                class="conversation--actions"
              >
                <AccordionItem
                  :title="$t('CONVERSATION_PARTICIPANTS.SIDEBAR_TITLE')"
                  :is-open="
                    isContactSidebarItemOpen('is_conv_participants_open')
                  "
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_conv_participants_open', value)
                  "
                >
                  <ConversationParticipant
                    :conversation-id="conversationId"
                    :inbox-id="inboxId"
                  />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'conversation_info'
                "
              >
                <AccordionItem
                  :title="
                    $t('CONVERSATION_SIDEBAR.ACCORDION.CONVERSATION_INFO')
                  "
                  :is-open="isContactSidebarItemOpen('is_conv_details_open')"
                  compact
                  @toggle="
                    value => toggleSidebarUIState('is_conv_details_open', value)
                  "
                >
                  <ConversationInfo
                    :conversation-attributes="conversationAdditionalAttributes"
                    :contact-attributes="contactAdditionalAttributes"
                  />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'contact_attributes'
                "
              >
                <AccordionItem
                  :title="
                    $t('CONVERSATION_SIDEBAR.ACCORDION.CONTACT_ATTRIBUTES')
                  "
                  :is-open="
                    isContactSidebarItemOpen('is_contact_attributes_open')
                  "
                  compact
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_contact_attributes_open', value)
                  "
                >
                  <CustomAttributes
                    attribute-type="contact_attribute"
                    attribute-from="conversation_contact_panel"
                    :contact-id="contact.id"
                    :empty-state-message="
                      $t('CONVERSATION_CUSTOM_ATTRIBUTES.NO_RECORDS_FOUND')
                    "
                  />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'previous_conversation'
                "
              >
                <AccordionItem
                  v-if="contact.id"
                  :title="
                    $t('CONVERSATION_SIDEBAR.ACCORDION.PREVIOUS_CONVERSATION')
                  "
                  :is-open="isContactSidebarItemOpen('is_previous_conv_open')"
                  compact
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_previous_conv_open', value)
                  "
                >
                  <ContactConversations
                    :contact-id="contact.id"
                    :conversation-id="conversationId"
                  />
                </AccordionItem>
              </div>
              <woot-feature-toggle
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'macros'
                "
                feature-key="macros"
              >
                <AccordionItem
                  :title="$t('CONVERSATION_SIDEBAR.ACCORDION.MACROS')"
                  :is-open="isContactSidebarItemOpen('is_macro_open')"
                  compact
                  @toggle="
                    value => toggleSidebarUIState('is_macro_open', value)
                  "
                >
                  <MacrosList :conversation-id="conversationId" />
                </AccordionItem>
              </woot-feature-toggle>
              <div
                v-else-if="
                  element.name === 'linear_issues' &&
                  isLinearFeatureEnabled &&
                  isLinearClientIdConfigured
                "
              >
                <AccordionItem
                  :title="$t('CONVERSATION_SIDEBAR.ACCORDION.LINEAR_ISSUES')"
                  :is-open="isContactSidebarItemOpen('is_linear_issues_open')"
                  compact
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_linear_issues_open', value)
                  "
                >
                  <LinearSetupCTA v-if="!isLinearConnected" />
                  <LinearIssuesList v-else :conversation-id="conversationId" />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  element.name === 'shopify_orders' && isShopifyFeatureEnabled
                "
              >
                <AccordionItem
                  :title="$t('CONVERSATION_SIDEBAR.ACCORDION.SHOPIFY_ORDERS')"
                  :is-open="isContactSidebarItemOpen('is_shopify_orders_open')"
                  compact
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_shopify_orders_open', value)
                  "
                >
                  <ShopifyOrdersList :contact-id="contactId" />
                </AccordionItem>
              </div>
              <div
                v-else-if="
                  !HIDDEN_CONTACT_SIDEBAR_ITEMS.includes(element.name) &&
                  element.name === 'contact_notes'
                "
              >
                <AccordionItem
                  :title="$t('CONVERSATION_SIDEBAR.ACCORDION.CONTACT_NOTES')"
                  :is-open="isContactSidebarItemOpen('is_contact_notes_open')"
                  compact
                  @toggle="
                    value =>
                      toggleSidebarUIState('is_contact_notes_open', value)
                  "
                >
                  <ContactNotes :contact-id="contactId" />
                </AccordionItem>
              </div>
              <div v-else-if="element.name === 'shared_files'">
                <AccordionItem
                  :title="$t('CONVERSATION_SIDEBAR.ACCORDION.SHARED_FILES')"
                  :is-open="isContactSidebarItemOpen('is_shared_files_open')"
                  compact
                  @toggle="
                    value => toggleSidebarUIState('is_shared_files_open', value)
                  "
                >
                  <SharedFiles />
                </AccordionItem>
              </div>
            </template>
          </Draggable>
        </div>
      </div>
    </div>
  </div>
</template>

<style lang="scss" scoped>
@media (min-width: 900px) {
  .rotta-contact-panel--window .rotta-contact-panel__grid {
    display: grid;
    grid-template-columns: minmax(300px, 380px) minmax(0, 1fr);
    align-items: start;
    min-height: 100%;
  }

  .rotta-contact-panel--window .rotta-contact-panel__main {
    position: sticky;
    top: 0;
    border-inline-end: 1px solid rgb(var(--slate-12) / 0.08);
  }

  .rotta-contact-panel--window .rotta-contact-panel__details {
    padding: 0.5rem 0.75rem 1rem;
  }
}

:deep(.contact--profile) {
  @apply pb-3 border-b border-solid border-n-weak;
}
</style>

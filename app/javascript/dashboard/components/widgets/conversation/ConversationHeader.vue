<script setup>
import { computed, ref } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize, useMediaQuery } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import MoreActions from './MoreActions.vue';
import Avatar from 'next/avatar/Avatar.vue';
import SLACardLabel from './components/SLACardLabel.vue';
import ConversationAiStatus from './ConversationAiStatus.vue';
import RottaArchiveRecoveryBadge from './RottaArchiveRecoveryBadge.vue';
import PickupContactName from 'dashboard/components-next/Conversation/Pickups/PickupContactName.vue';
import MoveRouteBar from 'dashboard/components-next/Conversation/Pickups/MoveRouteBar.vue';
import {
  CLOSED_PICKUP_LABEL,
  PICKUP_SUFFIX_KEY,
} from 'dashboard/helper/rottaPickup';
import { editPickupDates } from 'dashboard/composables/useRottaPickupDialog';
import ConversationCallButton from './ConversationCallButton.vue';
import HubTrail from 'dashboard/components-next/RottaHub/HubTrail.vue';
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { getOriginalAvatarUrl } from 'dashboard/helper/avatarUrl';
import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';
import { useContactPhoto } from 'dashboard/composables/useContactPhoto';

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const isWideHeader = useMediaQuery('(min-width: 1280px)');
// On one row the header also holds the name, the dates and the actions:
// below this width the trail keeps only its seals, named in the tooltips.
const compactHubTrail = computed(
  () => isWideHeader.value && width.value < 1040
);
// Same idea for the route: the dates go under the cities when space is short.
const stackedMoveRoute = computed(
  () => width.value < (isWideHeader.value ? 1040 : 560)
);
const { isAWebWidgetInbox } = useInbox();
const { updateUISettings } = useUISettings();

const currentChat = computed(() => store.getters.getSelectedChat);
const closedPickup = computed(
  () => currentChat.value?.labels?.includes(CLOSED_PICKUP_LABEL) === true
);
const editPickupDate = () => editPickupDates(currentChat.value.id, store);
const accountId = computed(() => store.getters.getCurrentAccountId);

const chatMetadata = computed(() => props.chat.meta);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_participating: 'participating',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const isHMACVerified = computed(() => {
  if (!isAWebWidgetInbox.value) {
    return true;
  }
  return chatMetadata.value.hmac_verified;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);

const currentContactAvatarUrl = computed(() =>
  getOriginalAvatarUrl(
    currentContact.value?.avatar_url || currentContact.value?.thumbnail
  )
);
const openContactProfile = () => {
  updateUISettings({
    is_contact_sidebar_open: true,
    is_copilot_panel_open: false,
  });
};

// The photo opens full size, like WhatsApp; without a photo the avatar
// opens the contact panel instead.
const showPhoto = ref(false);
const { fullUrl: fullPhotoUrl, load: loadFullPhoto } =
  useContactPhoto(currentContact);
const photoAttachment = computed(() => ({
  id: `contact-photo-${currentContact.value?.id}`,
  file_type: 'image',
  data_url: fullPhotoUrl.value || currentContactAvatarUrl.value,
  thumb_url: currentContact.value?.thumbnail || '',
  sender: { name: currentContact.value?.name || '' },
}));
const onAvatarClick = () => {
  if (!currentContactAvatarUrl.value) {
    openContactProfile();
    return;
  }
  showPhoto.value = true;
  loadFullPhoto();
};

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const snoozedDisplayText = computed(() => {
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(
  () => props.chat?.applied_sla?.id && !currentContact.value?.blocked
);

const hasKelvinCaioLabel = computed(() =>
  props.chat?.labels?.includes('kelvin-caio')
);

const copyConversationId = async () => {
  try {
    await copyTextToClipboard(String(props.chat.id));
    useAlert(t('CONVERSATION.HEADER.COPY_ID_SUCCESS'));
  } catch (error) {
    // error
  }
};
</script>

<template>
  <div
    ref="conversationHeader"
    class="rotta-conversation-header flex flex-col flex-none gap-3 items-center justify-between w-full min-w-0 xl:flex-row px-3 pt-3 pb-2 min-h-24 xl:min-h-12"
    :class="{ 'rotta-kelvin-header': hasKelvinCaioLabel }"
  >
    <div
      class="flex items-center justify-start w-full xl:w-auto max-w-full min-w-0 xl:flex-1"
      :class="{ 'xl:min-w-44': closedPickup }"
    >
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        class="me-2"
      />
      <button
        type="button"
        class="rotta-header-avatar-button"
        :class="{
          'rotta-header-avatar-button--photo': currentContactAvatarUrl,
        }"
        :aria-label="
          currentContactAvatarUrl
            ? $t('CONVERSATION.HEADER.OPEN_PHOTO')
            : $t('CONVERSATION.SIDEBAR.CONTACT')
        "
        :title="
          currentContactAvatarUrl
            ? $t('CONVERSATION.HEADER.OPEN_PHOTO')
            : $t('CONVERSATION.SIDEBAR.CONTACT')
        "
        @click="onAvatarClick"
      >
        <Avatar
          :name="currentContact.name"
          :src="currentContactAvatarUrl"
          :size="44"
          :status="currentContact.availability_status"
          rounded-full
          class="rounded-full"
          hide-offline-status
        />
      </button>
      <div class="flex flex-col items-start min-w-0 ms-2 overflow-hidden">
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <button
            type="button"
            class="rotta-header-name text-sm font-medium truncate leading-tight text-n-slate-12"
            :title="$t('CONVERSATION.HEADER.OPEN_CONTACT')"
            @click="openContactProfile"
          >
            <PickupContactName
              :name="currentContact.name"
              :suffix="currentContact.custom_attributes?.[PICKUP_SUFFIX_KEY]"
              :allow-legacy="closedPickup"
              :show-date="!closedPickup"
            />
          </button>
          <ConversationAiStatus
            v-if="currentChat?.id"
            :conversation-id="currentChat.id"
            density="header"
          />
          <fluent-icon
            v-if="!isHMACVerified"
            v-tooltip="$t('CONVERSATION.UNVERIFIED_SESSION')"
            size="14"
            class="text-n-amber-10 my-0 mx-0 min-w-[14px] flex-shrink-0"
            icon="warning"
          />
        </div>

        <div
          class="flex items-center gap-1 overflow-hidden text-xs conversation--header--actions text-n-slate-11 text-ellipsis whitespace-nowrap"
        >
          <button
            type="button"
            class="truncate text-label-small text-n-slate-11 hover:text-n-slate-12 !p-0 cucursor-pointer"
            @click="copyConversationId"
          >
            {{ `#${chat.id}` }}
          </button>
          <span v-if="hasMultipleInboxes" aria-hidden="true">{{
            '\u2022'
          }}</span>
          <InboxName v-if="hasMultipleInboxes" :inbox="inbox" class="!mx-0" />
          <span v-if="isSnoozed">•</span>
          <span v-if="isSnoozed" class="font-medium text-n-amber-10">
            {{ snoozedDisplayText }}
          </span>
          <RottaArchiveRecoveryBadge :conversation="chat" class="ms-1" />
        </div>
      </div>
    </div>
    <div
      v-if="closedPickup"
      class="flex w-full min-w-0 flex-wrap items-center gap-2 xl:w-auto xl:justify-center"
    >
      <MoveRouteBar
        :conversation-id="currentChat.id"
        :contact="currentContact"
        :schedule="currentChat.rotta_pickup"
        :name="currentContact.name"
        :suffix="currentContact.custom_attributes?.[PICKUP_SUFFIX_KEY]"
        :stacked="stackedMoveRoute"
        @edit-dates="editPickupDate"
      />
    </div>
    <HubTrail
      :contact="currentContact"
      :conversation-id="currentChat?.id"
      :compact="compactHubTrail"
      :show-register="closedPickup"
      :closed="closedPickup"
      sync
      class="w-full xl:w-auto"
    />
    <div
      class="flex flex-row flex-wrap items-center justify-start xl:[justify-content:safe_flex-end] min-w-0 xl:flex-1 gap-2 w-full xl:w-auto header-actions-wrap"
    >
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <ConversationCallButton :inbox="inbox" :chat="currentChat" />
      <MoreActions :conversation-id="currentChat.id" />
    </div>
    <GalleryView
      v-if="showPhoto"
      v-model:show="showPhoto"
      :attachment="photoAttachment"
      :all-attachments="[photoAttachment]"
      :caption="$t('CONVERSATION.HEADER.PROFILE_PHOTO')"
      @close="showPhoto = false"
    />
  </div>
</template>

<style scoped>
.rotta-header-avatar-button {
  flex: 0 0 auto;
  padding: 0;
  background: transparent;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
}

.rotta-header-avatar-button--photo {
  cursor: zoom-in;
}

.rotta-header-name {
  max-width: 100%;
  min-width: 0;
  padding: 0;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.375rem;
  cursor: pointer;
}

.rotta-header-name:hover {
  text-decoration: underline;
  text-decoration-color: rgb(var(--slate-8));
  text-underline-offset: 3px;
}

.rotta-header-name:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-header-avatar-button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 3px;
}

.rotta-kelvin-header {
  box-shadow: inset 0 -2px 0 #c026d3;
}
</style>

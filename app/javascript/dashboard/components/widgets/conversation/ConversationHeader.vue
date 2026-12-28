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
import ContactPhotoViewer from 'dashboard/components-next/Contacts/ContactPhotoViewer.vue';
import { useContactPhoto } from 'dashboard/composables/useContactPhoto';
import GoogleMapsButton from 'dashboard/components-next/RottaMap/GoogleMapsButton.vue';
import { routeFromProfile } from 'dashboard/helper/rottaRouteMap';
import { contractPending, openContract } from 'dashboard/helper/clientPaper';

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
const { uiSettings, updateUISettings } = useUISettings();
const isProfileOpen = computed(
  () => !!uiSettings.value?.is_contact_sidebar_open
);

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
// The profile button opens and closes the panel, like WhatsApp's header.
const toggleContactProfile = () => {
  updateUISettings({
    is_contact_sidebar_open: !isProfileOpen.value,
    is_copilot_panel_open: false,
  });
};

// Google Maps shortcut: the route already filled from the move profile.
const headerRoute = computed(() =>
  routeFromProfile(currentContact.value?.custom_attributes?.rotta_move_profile)
);

// Like WhatsApp, a click anywhere on the header bar opens the contact,
// except on its own controls (buttons, links, route, documents, menus).
const HEADER_CONTROLS =
  'button, a, input, select, textarea, label, [role="button"], [role="menu"], [role="menuitem"], [role="dialog"], [data-popover-content]';
const onHeaderClick = event => {
  if (event.defaultPrevented || event.button !== 0) return;
  if (event.target.closest?.(HEADER_CONTROLS)) return;
  if (String(window.getSelection?.() || '').trim()) return;
  openContactProfile();
};

// The photo opens full size, like WhatsApp; without a photo the avatar
// opens the contact panel instead.
const showPhoto = ref(false);
const { fullUrl: fullPhotoUrl, load: loadFullPhoto } =
  useContactPhoto(currentContact);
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

// "Fazer contrato" for every client whose contract was not made yet. Once it
// is on the trail, the trail itself opens it.
const canMakeContract = computed(
  () =>
    Boolean(currentContact.value?.id) &&
    inbox.value?.channel_type !== 'Channel::Email' &&
    contractPending(currentContact.value)
);
const makeContract = () =>
  openContract({
    conversationId: currentChat.value.id,
    contact: currentContact.value,
  });

// Rotta: the Gmail inbox lives in its own tab, so it does not count here.
const hasMultipleInboxes = computed(
  () =>
    store.getters['inboxes/getInboxes'].filter(
      item => item.channel_type !== 'Channel::Email'
    ).length > 1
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
    :title="$t('CONVERSATION.HEADER.OPEN_CONTACT')"
    @click="onHeaderClick"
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
            <span
              class="i-lucide-chevron-right rotta-header-name__chevron"
              aria-hidden="true"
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
      :closed="closedPickup"
      :schedule="currentChat?.rotta_pickup"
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
      <GoogleMapsButton
        v-if="headerRoute.origin || headerRoute.destination"
        variant="icon"
        :origin="headerRoute.origin"
        :destination="headerRoute.destination"
        :title="currentContact.name"
      />
      <button
        v-if="canMakeContract"
        type="button"
        class="rotta-toolbar-btn rotta-profile-toggle rotta-contract-btn"
        :aria-label="$t('ROTTA_HUB.CONTRACT.MENU')"
        :title="$t('ROTTA_HUB.CONTRACT.MENU')"
        @click="makeContract"
      >
        <span class="i-lucide-file-signature size-4" aria-hidden="true" />
        <span>{{ $t('ROTTA_HUB.CONTRACT.MENU') }}</span>
      </button>
      <button
        type="button"
        class="rotta-toolbar-btn rotta-profile-toggle"
        :class="{ 'is-open': isProfileOpen }"
        :aria-pressed="isProfileOpen"
        :aria-label="$t('CONVERSATION.HEADER.PROFILE_BUTTON')"
        :title="$t('CONVERSATION.HEADER.OPEN_CONTACT')"
        @click="toggleContactProfile"
      >
        <span class="i-ph-user-circle-fill size-4" aria-hidden="true" />
        <span>{{ $t('CONVERSATION.HEADER.PROFILE_BUTTON') }}</span>
      </button>
      <ConversationCallButton :inbox="inbox" :chat="currentChat" />
      <MoreActions :conversation-id="currentChat.id" />
    </div>
    <ContactPhotoViewer
      v-if="showPhoto"
      :preview="currentContact.thumbnail || currentContactAvatarUrl"
      :full="fullPhotoUrl"
      :name="currentContact.name"
      :phone="currentContact.phone_number"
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

.rotta-conversation-header {
  cursor: pointer;
}

.rotta-header-name {
  display: inline-flex;
  align-items: center;
  gap: 0.125rem;
  max-width: 100%;
  min-width: 0;
  margin-inline-start: -0.375rem;
  padding: 0.125rem 0.25rem 0.125rem 0.375rem;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
  cursor: pointer;
  transition: background-color 150ms ease;
}

.rotta-header-name__chevron {
  flex: 0 0 auto;
  width: 0.875rem;
  height: 0.875rem;
  color: rgb(var(--slate-10));
  transition: transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

@media (hover: hover) and (pointer: fine) {
  .rotta-header-name:hover {
    background: rgb(var(--slate-12) / 0.06);
  }

  .rotta-header-name:hover .rotta-header-name__chevron {
    transform: translateX(2px);
  }
}

.rotta-profile-toggle {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  height: 2rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.06);
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition:
    background-color 150ms ease,
    color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-profile-toggle:hover {
  background: rgb(var(--slate-12) / 0.1);
}

.rotta-profile-toggle:active {
  transform: scale(0.96);
}

.rotta-profile-toggle.is-open {
  color: #fff;
  background: rgb(var(--brand));
}

.rotta-profile-toggle:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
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

<style>
/* Phones: the conversation header takes three rows instead of four (212px to
   162px on a 390px screen). Maps, profile, labels, pin and menu share one
   row, and the profile button keeps only its icon (its name stays in the
   title and the aria-label). */
@media (max-width: 767px) {
  .rotta-conversation-header {
    gap: 0.5rem !important;
    min-height: 0 !important;
    padding-top: 0.5rem !important;
  }

  .rotta-conversation-header .header-actions-wrap {
    flex-wrap: nowrap !important;
  }

  .rotta-conversation-header .header-actions-wrap > .actions--container {
    flex: 1 1 0;
    flex-wrap: nowrap;
    min-width: 0;
  }

  .rotta-conversation-header .rotta-profile-toggle > span:not([class*='i-']) {
    display: none;
  }
}
</style>

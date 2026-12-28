<script setup>
import { onMounted, computed, ref, toRefs } from 'vue';
import { useEmitter } from 'dashboard/composables/emitter';
import { useTimeoutFn } from '@vueuse/core';
import { provideMessageContext } from './provider.js';
import { useAlert, useTrack } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useConversationLabels } from 'dashboard/composables/useConversationLabels';
import { emitter } from 'shared/helpers/mitt';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { LocalStorage } from 'shared/helpers/localStorage';
import { ACCOUNT_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { getInboxIconByType } from 'dashboard/helper/inbox';
import { isRottaReplyMessage } from 'shared/mixins/inboxMixin';
import {
  getLabelPresentationColor,
  useLabelPresentation,
} from 'dashboard/helper/rottaLabelPresentation';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import {
  MESSAGE_TYPES,
  ATTACHMENT_TYPES,
  MESSAGE_VARIANTS,
  SENDER_TYPES,
  ORIENTATION,
  MESSAGE_STATUS,
  CONTENT_TYPES,
} from './constants';

import Avatar from 'next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';

import TextBubble from './bubbles/Text/Index.vue';
import ActivityBubble from './bubbles/Activity.vue';
import ImageBubble from './bubbles/Image.vue';
import FileBubble from './bubbles/File.vue';
import AudioBubble from './bubbles/Audio.vue';
import VideoBubble from './bubbles/Video.vue';
import EmbedBubble from './bubbles/Embed.vue';
import FallbackBubble from './bubbles/Fallback.vue';
import InstagramStoryBubble from './bubbles/InstagramStory.vue';
import EmailBubble from './bubbles/Email/Index.vue';
import UnsupportedBubble from './bubbles/Unsupported.vue';
import ViewOnceBubble from './bubbles/ViewOnce.vue';
import { isViewOnceNotice } from './helpers/messageContent';
import ContactBubble from './bubbles/Contact.vue';
import DyteBubble from './bubbles/Dyte.vue';
import LocationBubble from './bubbles/Location.vue';
import CSATBubble from './bubbles/CSAT.vue';
import FormBubble from './bubbles/Form.vue';
import VoiceCallBubble from './bubbles/VoiceCall.vue';
import WhatsappFlowResponseBubble from './bubbles/WhatsappFlowResponse.vue';
import WhatsappReferral from './bubbles/Text/WhatsappReferral.vue';

import MessageError from './MessageError.vue';
import ContextMenu from 'dashboard/modules/conversations/components/MessageContextMenu.vue';
import { useBranding } from 'shared/composables/useBranding';
import MessageApi from 'dashboard/api/inbox/message.js';
import { canMakeContract } from 'dashboard/components-next/RottaHub/makeContract';
import MakeContractPill from 'dashboard/components-next/RottaHub/MakeContractPill.vue';

/**
 * @typedef {Object} Attachment
 * @property {number} id - Unique identifier for the attachment
 * @property {number} messageId - ID of the associated message
 * @property {'image'|'audio'|'video'|'file'|'location'|'fallback'|'share'|'story_mention'|'contact'|'ig_reel'} fileType - Type of the attachment (file or image)
 * @property {number} accountId - ID of the associated account
 * @property {string|null} extension - File extension
 * @property {string} dataUrl - URL to access the full attachment data
 * @property {string} thumbUrl - URL to access the thumbnail version
 * @property {number} fileSize - Size of the file in bytes
 * @property {number|null} width - Width of the image if applicable
 * @property {number|null} height - Height of the image if applicable
 */

/**
 * @typedef {Object} Sender
 * @property {Object} additional_attributes - Additional attributes of the sender
 * @property {Object} custom_attributes - Custom attributes of the sender
 * @property {string} email - Email of the sender
 * @property {number} id - ID of the sender
 * @property {string|null} identifier - Identifier of the sender
 * @property {string} name - Name of the sender
 * @property {string|null} phone_number - Phone number of the sender
 * @property {string} thumbnail - Thumbnail URL of the sender
 * @property {string} type - Type of sender
 */

/**
 * @typedef {Object} ContentAttributes
 * @property {string} externalError - an error message to be shown if the message failed to send
 */

/**
 * @typedef {Object} Props
 * @property {('sent'|'delivered'|'read'|'failed'|'progress')} status - The delivery status of the message
 * @property {ContentAttributes} [contentAttributes={}] - Additional attributes of the message content
 * @property {Attachment[]} [attachments=[]] - The attachments associated with the message
 * @property {Sender|null} [sender=null] - The sender information
 * @property {boolean} [private=false] - Whether the message is private
 * @property {number|null} [senderId=null] - The ID of the sender
 * @property {number} createdAt - Timestamp when the message was created
 * @property {number} currentUserId - The ID of the current user
 * @property {number} id - The unique identifier for the message
 * @property {number} messageType - The type of message (must be one of MESSAGE_TYPES)
 * @property {string|null} [error=null] - Error message if the message failed to send
 * @property {string|null} [senderType=null] - The type of the sender
 * @property {string} content - The message content
 * @property {boolean} [groupWithNext=false] - Whether the message should be grouped with the next message
 * @property {Object|null} [inReplyTo=null] - The message to which this message is a reply
 * @property {boolean} [isEmailInbox=false] - Whether the message is from an email inbox
 * @property {number} conversationId - The ID of the conversation to which the message belongs
 * @property {number} inboxId - The ID of the inbox to which the message belongs
 */

// eslint-disable-next-line vue/define-macros-order
const props = defineProps({
  id: { type: Number, required: true },
  messageType: {
    type: Number,
    required: true,
    validator: value => Object.values(MESSAGE_TYPES).includes(value),
  },
  status: {
    type: String,
    required: true,
    validator: value => Object.values(MESSAGE_STATUS).includes(value),
  },
  attachments: { type: Array, default: () => [] },
  call: { type: Object, default: null }, // eslint-disable-line vue/no-unused-properties
  content: { type: String, default: null },
  contentAttributes: { type: Object, default: () => ({}) },
  contentType: {
    type: String,
    default: 'text',
    validator: value => Object.values(CONTENT_TYPES).includes(value),
  },
  conversationId: { type: Number, required: true },
  createdAt: { type: Number, required: true }, // eslint-disable-line vue/no-unused-properties
  currentUserId: { type: Number, required: true }, // eslint-disable-line vue/no-unused-properties
  groupWithNext: { type: Boolean, default: false },
  inboxId: { type: Number, default: null }, // eslint-disable-line vue/no-unused-properties
  inboxSupportsReplyTo: { type: Object, default: () => ({}) },
  inReplyTo: { type: Object, default: null }, // eslint-disable-line vue/no-unused-properties
  isEmailInbox: { type: Boolean, default: false },
  private: { type: Boolean, default: false },
  additionalAttributes: { type: Object, default: () => ({}) }, // eslint-disable-line vue/no-unused-properties
  sender: { type: Object, default: null },
  senderId: { type: Number, default: null },
  senderType: { type: String, default: null },
  sourceId: { type: String, default: '' }, // eslint-disable-line vue/no-unused-properties
  starred: { type: Boolean, default: false },
  deletedContentAvailable: { type: Boolean, default: false },
});

const emit = defineEmits(['retry']);

const contextMenuPosition = ref({});
const showBackgroundHighlight = ref(false);
const showContextMenu = ref(false);
const menuAnchorTop = ref(null);
const menuBoundaryBottom = ref(null);
const menuAlignEnd = ref(false);
const menuReactionsOnly = ref(false);
const showDeletedContentModal = ref(false);
const deletedContent = ref('');
const isDeletedContentLoading = ref(false);
const { t } = useI18n();
const route = useRoute();
const inboxGetter = useMapGetter('inboxes/getInbox');
const inbox = computed(() => inboxGetter.value(props.inboxId) || {});
const isOnChatwootCloud = useMapGetter('globalConfig/isOnChatwootCloud');
const { replaceInstallationName } = useBranding();
const { accountLabels, savedLabels } = useConversationLabels();
const { presentation } = useLabelPresentation();

const messageLabelBorderColor = computed(() => {
  if (presentation.value !== 'message-border') return '';

  const activeLabel = accountLabels.value.find(label =>
    savedLabels.value.includes(label.title)
  );
  return activeLabel ? getLabelPresentationColor(activeLabel) : '';
});

const messageBubbleShellStyle = computed(() =>
  messageLabelBorderColor.value
    ? { '--rotta-message-label-color': messageLabelBorderColor.value }
    : {}
);

const isCaptainMessage = computed(() => {
  const senderType = props.sender?.type ?? props.senderType;
  return senderType === SENDER_TYPES.CAPTAIN_ASSISTANT;
});

/**
 * Computes the message variant based on props
 * @type {import('vue').ComputedRef<'user'|'agent'|'activity'|'private'|'bot'|'template'>}
 */
const variant = computed(() => {
  if (props.private) return MESSAGE_VARIANTS.PRIVATE;

  if (props.isEmailInbox) {
    const emailInboxTypes = [MESSAGE_TYPES.INCOMING, MESSAGE_TYPES.OUTGOING];
    if (emailInboxTypes.includes(props.messageType)) {
      return MESSAGE_VARIANTS.EMAIL;
    }
  }

  if (props.contentType === CONTENT_TYPES.INCOMING_EMAIL) {
    return MESSAGE_VARIANTS.EMAIL;
  }

  if (props.status === MESSAGE_STATUS.FAILED) return MESSAGE_VARIANTS.ERROR;
  if (props.contentAttributes?.isUnsupported)
    return MESSAGE_VARIANTS.UNSUPPORTED;

  if (props.contentAttributes?.externalEcho) {
    return MESSAGE_VARIANTS.AGENT;
  }

  const isBot =
    props.sender?.type === SENDER_TYPES.AGENT_BOT ||
    props.senderType === SENDER_TYPES.AGENT_BOT ||
    (!props.sender && !props.additionalAttributes?.senderName);
  if (isBot && props.messageType === MESSAGE_TYPES.OUTGOING) {
    return MESSAGE_VARIANTS.BOT;
  }

  const variants = {
    [MESSAGE_TYPES.INCOMING]: MESSAGE_VARIANTS.USER,
    [MESSAGE_TYPES.ACTIVITY]: MESSAGE_VARIANTS.ACTIVITY,
    [MESSAGE_TYPES.OUTGOING]: MESSAGE_VARIANTS.AGENT,
    [MESSAGE_TYPES.TEMPLATE]: MESSAGE_VARIANTS.TEMPLATE,
  };

  return variants[props.messageType] || MESSAGE_VARIANTS.USER;
});

const isBotOrAgentMessage = computed(() => {
  if (props.messageType === MESSAGE_TYPES.ACTIVITY) {
    return false;
  }
  // if an outgoing message is still processing, then it's definitely a
  // message sent by the current user
  if (
    props.status === MESSAGE_STATUS.PROGRESS &&
    props.messageType === MESSAGE_TYPES.OUTGOING
  ) {
    return true;
  }
  const senderId = props.senderId ?? props.sender?.id;
  const senderType = props.sender?.type ?? props.senderType;

  if (!senderType || !senderId) {
    return true;
  }

  if (
    [SENDER_TYPES.AGENT_BOT, SENDER_TYPES.CAPTAIN_ASSISTANT].includes(
      senderType
    )
  ) {
    return true;
  }

  return senderType.toLowerCase() === SENDER_TYPES.USER.toLowerCase();
});

/**
 * Computes the message orientation based on sender type and message type
 * @returns {import('vue').ComputedRef<'left'|'right'|'center'>} The computed orientation
 */
const orientation = computed(() => {
  if (isBotOrAgentMessage.value) {
    return ORIENTATION.RIGHT;
  }

  if (props.messageType === MESSAGE_TYPES.ACTIVITY) return ORIENTATION.CENTER;

  return ORIENTATION.LEFT;
});

const flexOrientationClass = computed(() => {
  const map = {
    [ORIENTATION.LEFT]: 'justify-start',
    [ORIENTATION.RIGHT]: 'justify-end',
    [ORIENTATION.CENTER]: 'justify-center',
  };

  return map[orientation.value];
});

const gridClass = computed(() => {
  const map = {
    [ORIENTATION.LEFT]: 'grid grid-cols-1fr',
    [ORIENTATION.RIGHT]: 'grid grid-cols-[1fr_24px]',
  };

  return map[orientation.value];
});

const gridTemplate = computed(() => {
  const map = {
    [ORIENTATION.LEFT]: `
      "bubble"
      "meta"
    `,
    [ORIENTATION.RIGHT]: `
      "bubble avatar"
      "meta spacer"
    `,
  };

  return map[orientation.value];
});

const shouldGroupWithNext = computed(() => {
  if (props.status === MESSAGE_STATUS.FAILED) return false;

  return props.groupWithNext;
});

const shouldShowAvatar = computed(() => {
  if (props.messageType === MESSAGE_TYPES.ACTIVITY) return false;
  if (orientation.value === ORIENTATION.LEFT) return false;

  return true;
});

const componentToRender = computed(() => {
  if (props.isEmailInbox && !props.private) {
    const emailInboxTypes = [MESSAGE_TYPES.INCOMING, MESSAGE_TYPES.OUTGOING];
    if (emailInboxTypes.includes(props.messageType)) return EmailBubble;
  }

  if (props.contentAttributes?.whatsappFlowResponse) {
    return WhatsappFlowResponseBubble;
  }

  if (props.contentType === CONTENT_TYPES.INPUT_CSAT) {
    return CSATBubble;
  }

  if (
    [CONTENT_TYPES.INPUT_SELECT, CONTENT_TYPES.FORM].includes(props.contentType)
  ) {
    return FormBubble;
  }

  if (props.contentType === CONTENT_TYPES.VOICE_CALL) {
    return VoiceCallBubble;
  }

  if (props.contentType === CONTENT_TYPES.INCOMING_EMAIL) {
    return EmailBubble;
  }

  if (props.contentAttributes?.isUnsupported) {
    return UnsupportedBubble;
  }

  if (isViewOnceNotice(props.content)) {
    return ViewOnceBubble;
  }

  if (props.contentAttributes.type === 'dyte') {
    return DyteBubble;
  }

  const instagramSharedTypes = [
    ATTACHMENT_TYPES.STORY_MENTION,
    ATTACHMENT_TYPES.IG_STORY,
    ATTACHMENT_TYPES.IG_STORY_REPLY,
    ATTACHMENT_TYPES.IG_POST,
  ];
  if (instagramSharedTypes.includes(props.contentAttributes.imageType)) {
    return InstagramStoryBubble;
  }

  if (Array.isArray(props.attachments) && props.attachments.length === 1) {
    const fileType = props.attachments[0].fileType;

    if (fileType === ATTACHMENT_TYPES.FALLBACK) return FallbackBubble;

    if (!props.content) {
      if (fileType === ATTACHMENT_TYPES.IMAGE) return ImageBubble;
      if (fileType === ATTACHMENT_TYPES.FILE) return FileBubble;
      if (fileType === ATTACHMENT_TYPES.AUDIO) return AudioBubble;
      if (fileType === ATTACHMENT_TYPES.VIDEO) return VideoBubble;
      if (fileType === ATTACHMENT_TYPES.IG_REEL) return VideoBubble;
      if (fileType === ATTACHMENT_TYPES.EMBED) return EmbedBubble;
      if (fileType === ATTACHMENT_TYPES.LOCATION) return LocationBubble;
    }
    // Attachment content is the name of the contact
    if (fileType === ATTACHMENT_TYPES.CONTACT) return ContactBubble;
  }

  return TextBubble;
});

const shouldShowContextMenu = computed(() => {
  return !props.contentAttributes?.isUnsupported;
});

const isBubble = computed(() => {
  return props.messageType !== MESSAGE_TYPES.ACTIVITY;
});

const isMessageDeleted = computed(() => {
  return props.contentAttributes?.deleted;
});

const canViewDeletedContent = computed(
  () => isMessageDeleted.value && props.deletedContentAvailable
);

const shouldShowWhatsappReferral = computed(
  () =>
    variant.value === MESSAGE_VARIANTS.USER &&
    !!props.contentAttributes?.referral
);

const isFailedOrProcessing = computed(
  () =>
    props.status === MESSAGE_STATUS.FAILED ||
    props.status === MESSAGE_STATUS.PROGRESS
);

const canReplyToMessage = computed(() => {
  const supportsReply =
    props.inboxSupportsReplyTo?.incoming ||
    props.inboxSupportsReplyTo?.outgoing ||
    isRottaReplyMessage({
      channelType: inbox.value?.channel_type,
      inboxId: props.inboxId,
      isEmailInbox: props.isEmailInbox,
    });
  return (
    isBubble.value &&
    !props.private &&
    supportsReply &&
    !isFailedOrProcessing.value &&
    !isMessageDeleted.value
  );
});

const payloadForContextMenu = computed(() => {
  return {
    id: props.id,
    content_attributes: props.contentAttributes,
    content: props.content,
    conversation_id: props.conversationId,
    message_type: props.messageType,
    content_type: props.contentType,
    private: props.private,
    source_id: props.sourceId,
    starred: props.starred,
    attachments: props.attachments,
  };
});

const contextMenuEnabledOptions = computed(() => {
  const hasText = !!props.content;
  const hasAttachments = !!(props.attachments && props.attachments.length > 0);

  const isOutgoing = props.messageType === MESSAGE_TYPES.OUTGOING;
  const isFailedOrProcessingMessage =
    props.status === MESSAGE_STATUS.FAILED ||
    props.status === MESSAGE_STATUS.PROGRESS;
  const hasProviderMessageId = !!props.sourceId;
  const isTextMessage = props.contentType === CONTENT_TYPES.TEXT;

  return {
    copy: hasText,
    delete:
      (hasText || hasAttachments) &&
      !isFailedOrProcessingMessage &&
      !isMessageDeleted.value,
    cannedResponse: isOutgoing && hasText && !isMessageDeleted.value,
    copyLink: !isFailedOrProcessingMessage,
    translate:
      !isFailedOrProcessingMessage && !isMessageDeleted.value && hasText,
    edit:
      isOutgoing &&
      !props.private &&
      isTextMessage &&
      hasProviderMessageId &&
      hasText &&
      !isFailedOrProcessingMessage &&
      !isMessageDeleted.value,
    reaction:
      hasProviderMessageId &&
      !isFailedOrProcessingMessage &&
      !isMessageDeleted.value,
    pin:
      hasProviderMessageId &&
      !isFailedOrProcessingMessage &&
      !isMessageDeleted.value,
    // Uazapi's forward endpoint is text-only in this integration; keep media
    // out of the menu until its upload contract is implemented end-to-end.
    forward: hasText && !isFailedOrProcessingMessage && !isMessageDeleted.value,
    star: !isFailedOrProcessingMessage && !isMessageDeleted.value,
    replyTo: canReplyToMessage.value,
    // Rotta: start a hub contract from the client's document (image or PDF).
    makeContract:
      !isFailedOrProcessingMessage &&
      !isMessageDeleted.value &&
      canMakeContract({
        incoming: props.messageType === MESSAGE_TYPES.INCOMING,
        attachments: props.attachments,
      }),
    report:
      isOnChatwootCloud.value &&
      isCaptainMessage.value &&
      !isMessageDeleted.value,
  };
});

const canShowQuickReaction = computed(
  () =>
    isBubble.value &&
    shouldShowContextMenu.value &&
    Boolean(contextMenuEnabledOptions.value.reaction)
);

const shouldRenderMessage = computed(() => {
  const hasAttachments = !!(props.attachments && props.attachments.length > 0);
  const isEmailContentType = props.contentType === CONTENT_TYPES.INCOMING_EMAIL;
  const isUnsupported = props.contentAttributes?.isUnsupported;
  const isAnIntegrationMessage =
    props.contentType === CONTENT_TYPES.INTEGRATIONS;
  const hasWhatsappFlowResponse =
    !!props.contentAttributes?.whatsappFlowResponse;
  const isFailedMessage = props.status === MESSAGE_STATUS.FAILED;
  const hasExternalError = !!props.contentAttributes?.externalError;

  return (
    hasAttachments ||
    props.content ||
    isEmailContentType ||
    isUnsupported ||
    isAnIntegrationMessage ||
    hasWhatsappFlowResponse ||
    shouldShowWhatsappReferral.value ||
    isFailedMessage ||
    hasExternalError
  );
});

function openContextMenu(e) {
  const shouldSkipContextMenu =
    e.target?.classList.contains('skip-context-menu') ||
    ['a', 'img'].includes(e.target?.tagName.toLowerCase());
  if (shouldSkipContextMenu || getSelection().toString()) {
    return;
  }

  e.preventDefault();
  if (e.type === 'contextmenu') {
    useTrack(ACCOUNT_EVENTS.OPEN_MESSAGE_CONTEXT_MENU);
  }
  menuAnchorTop.value = null;
  menuBoundaryBottom.value = null;
  menuAlignEnd.value = false;
  menuReactionsOnly.value = false;
  contextMenuPosition.value = {
    x: e.pageX || e.clientX,
    y: e.pageY || e.clientY,
  };
  showContextMenu.value = true;
}

// Anchors the menu to a hover button: it opens below the button, aligned to
// the bubble side, and flips above it when there is no room underneath.
function openAnchoredMenu(e, { reactionsOnly = false } = {}) {
  e.preventDefault();
  useTrack(ACCOUNT_EVENTS.OPEN_MESSAGE_CONTEXT_MENU);
  const { left, right, top, bottom } = e.currentTarget.getBoundingClientRect();
  const isOutgoing = orientation.value === ORIENTATION.RIGHT;
  menuAnchorTop.value = top;
  const list = e.currentTarget.closest('.conversation-panel');
  menuBoundaryBottom.value = list ? list.getBoundingClientRect().bottom : null;
  menuAlignEnd.value = isOutgoing;
  menuReactionsOnly.value = reactionsOnly;
  contextMenuPosition.value = {
    x: isOutgoing ? right : left,
    y: bottom + 6,
  };
  showContextMenu.value = true;
}

function openContextMenuFromTrigger(e) {
  openAnchoredMenu(e);
}

function openQuickReactions(e) {
  openAnchoredMenu(e, { reactionsOnly: true });
}

function closeContextMenu() {
  showContextMenu.value = false;
  contextMenuPosition.value = { x: null, y: null };
}

async function viewDeletedContent() {
  isDeletedContentLoading.value = true;
  try {
    const { data } = await MessageApi.getDeletedContent(
      props.conversationId,
      props.id
    );
    deletedContent.value = data.content;
    showDeletedContentModal.value = true;
  } catch (error) {
    useAlert(t('CONVERSATION.DELETED_CONTENT_ERROR'));
  } finally {
    isDeletedContentLoading.value = false;
  }
}

function closeDeletedContentModal() {
  showDeletedContentModal.value = false;
  deletedContent.value = '';
}

function handleReplyTo() {
  const replyStorageKey = LOCAL_STORAGE_KEYS.MESSAGE_REPLY_TO;
  const { conversationId, id: replyTo } = props;

  LocalStorage.updateJsonStore(replyStorageKey, conversationId, replyTo);
  emitter.emit(BUS_EVENTS.TOGGLE_REPLY_TO_MESSAGE, props);
}

const avatarInfo = computed(() => {
  if (props.contentAttributes?.externalEcho) {
    const { name, avatar_url, channel_type, medium, voice_enabled } =
      inbox.value;
    const iconName = avatar_url
      ? null
      : getInboxIconByType(channel_type, medium, 'fill', voice_enabled);
    return {
      name: iconName ? '' : name || t('CONVERSATION.NATIVE_APP'),
      src: avatar_url || '',
      iconName,
    };
  }

  // If no sender, check for Slack (or other integration) sender info
  if (!props.sender) {
    const { senderName, senderAvatarUrl } = props.additionalAttributes || {};
    if (senderName) {
      return { name: senderName, src: senderAvatarUrl ?? '' };
    }
    return { name: t('CONVERSATION.BOT'), src: '' };
  }

  const { sender } = props;
  const { name, type, avatarUrl, thumbnail } = sender || {};

  // If sender type is agent bot, use avatarUrl
  if ([SENDER_TYPES.AGENT_BOT, SENDER_TYPES.CAPTAIN_ASSISTANT].includes(type)) {
    return {
      name: name ?? '',
      src: avatarUrl ?? '',
    };
  }

  // For all other senders, use thumbnail
  return {
    name: name ?? '',
    src: thumbnail ?? '',
  };
});

const avatarTooltip = computed(() => {
  if (props.contentAttributes?.externalEcho) {
    return replaceInstallationName(t('CONVERSATION.NATIVE_APP_ADVISORY'));
  }
  if (avatarInfo.value.name === '') return '';
  return `${t('CONVERSATION.SENT_BY')} ${avatarInfo.value.name}`;
});

const setupHighlightTimer = () => {
  if (Number(route.query.messageId) !== Number(props.id)) {
    return;
  }

  showBackgroundHighlight.value = true;
  const HIGHLIGHT_TIMER = 1000;
  useTimeoutFn(() => {
    showBackgroundHighlight.value = false;
  }, HIGHLIGHT_TIMER);
};

onMounted(setupHighlightTimer);

// Clicking a quote scrolls to the original (MessagesView) and flashes it
// for a moment, as WhatsApp does.
const isFlashing = ref(false);
const FLASH_MS = 1200;
const { start: startFlashTimer, stop: stopFlashTimer } = useTimeoutFn(
  () => {
    isFlashing.value = false;
  },
  FLASH_MS,
  { immediate: false }
);
useEmitter(BUS_EVENTS.SCROLL_TO_MESSAGE, payload => {
  if (Number(payload?.messageId) !== Number(props.id)) return;
  stopFlashTimer();
  isFlashing.value = false;
  requestAnimationFrame(() => {
    isFlashing.value = true;
    startFlashTimer();
  });
});

// Lets a voice note find the next one from the same sender.
const senderKey = computed(() => {
  const senderId = props.senderId ?? props.sender?.id ?? '';
  const senderType = props.sender?.type ?? props.senderType ?? '';
  return `${props.messageType}:${senderType}:${senderId}`;
});

// Swipe a bubble to the right on a touch screen to reply (WhatsApp).
const SWIPE_THRESHOLD = 60;
const SWIPE_MAX = 80;
const swipeOffset = ref(0);
const isSwiping = ref(false);
let swipeStart = null;

const onTouchStart = event => {
  if (!canReplyToMessage.value || event.touches.length !== 1) return;
  const touch = event.touches[0];
  swipeStart = { x: touch.clientX, y: touch.clientY, locked: null };
};

const onTouchMove = event => {
  if (!swipeStart) return;
  const touch = event.touches[0];
  const dx = touch.clientX - swipeStart.x;
  const dy = touch.clientY - swipeStart.y;
  if (swipeStart.locked === null) {
    if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
    // Only a mostly horizontal drag to the right is a swipe; anything else
    // stays a normal scroll.
    swipeStart.locked = dx > 0 && Math.abs(dx) > Math.abs(dy) * 1.5;
    if (!swipeStart.locked) {
      swipeStart = null;
      return;
    }
    isSwiping.value = true;
  }
  swipeOffset.value = Math.max(0, Math.min(SWIPE_MAX, dx));
};

const onTouchEnd = () => {
  if (swipeStart?.locked && swipeOffset.value >= SWIPE_THRESHOLD) {
    handleReplyTo();
  }
  swipeStart = null;
  isSwiping.value = false;
  swipeOffset.value = 0;
};

const swipeStyle = computed(() =>
  swipeOffset.value ? { transform: `translateX(${swipeOffset.value}px)` } : {}
);
const swipeHintStyle = computed(() => ({
  opacity: Math.min(1, swipeOffset.value / SWIPE_THRESHOLD),
  transform: `scale(${swipeOffset.value >= SWIPE_THRESHOLD ? 1 : 0.8})`,
}));

const isFailed = computed(() => props.status === MESSAGE_STATUS.FAILED);

const shellToneClass = computed(() => {
  if (variant.value === MESSAGE_VARIANTS.PRIVATE) return 'rotta-shell--private';
  if (variant.value === MESSAGE_VARIANTS.ERROR) return 'rotta-shell--failed';
  if (orientation.value === ORIENTATION.RIGHT) return 'rotta-shell--outgoing';
  return 'rotta-shell--incoming';
});

provideMessageContext({
  ...toRefs(props),
  isPrivate: computed(() => props.private),
  variant,
  orientation,
  isBotOrAgentMessage,
  shouldGroupWithNext,
});
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="shouldRenderMessage"
    :id="`message${props.id}`"
    class="flex w-full mb-2 message-bubble-container rotta-message-bubble-container"
    :data-message-id="props.id"
    :data-sender-key="senderKey"
    :class="[
      flexOrientationClass,
      {
        'group-with-next': shouldGroupWithNext,
        'bg-n-alpha-1': showBackgroundHighlight,
        'rotta-message--flash': isFlashing,
        'message--incoming': orientation === ORIENTATION.LEFT,
        'message--outgoing': orientation === ORIENTATION.RIGHT,
        'message--activity': orientation === ORIENTATION.CENTER,
        'message--failed': status === MESSAGE_STATUS.FAILED,
        'message--private': variant === MESSAGE_VARIANTS.PRIVATE,
      },
    ]"
  >
    <div
      v-if="variant === MESSAGE_VARIANTS.ACTIVITY"
      class="min-w-0 max-w-full"
    >
      <ActivityBubble :content="content" />
    </div>
    <div
      v-else
      :class="[
        gridClass,
        {
          'gap-y-1': contentAttributes.externalError || isFailed,
          'w-full': variant === MESSAGE_VARIANTS.EMAIL,
        },
      ]"
      class="gap-x-2"
      :style="{
        gridTemplateAreas: gridTemplate,
      }"
    >
      <div
        v-if="!shouldGroupWithNext && shouldShowAvatar"
        v-tooltip.left-end="avatarTooltip"
        class="[grid-area:avatar] flex items-end"
      >
        <Avatar v-bind="avatarInfo" :size="24" rounded-full />
      </div>
      <div
        class="[grid-area:bubble] flex min-w-0"
        :class="{
          'ltr:ml-8 rtl:mr-8 justify-end': orientation === ORIENTATION.RIGHT,
          'ltr:mr-8 rtl:ml-8': orientation === ORIENTATION.LEFT,
          'flex-col items-start gap-2': shouldShowWhatsappReferral,
        }"
        @contextmenu="openContextMenu($event)"
      >
        <div
          class="rotta-message-bubble-shell relative min-w-0 max-w-full"
          :class="[
            shellToneClass,
            {
              'rotta-message-bubble-shell--label-border':
                messageLabelBorderColor,
              'is-swiping': isSwiping,
            },
          ]"
          :style="[messageBubbleShellStyle, swipeStyle]"
          @touchstart.passive="onTouchStart"
          @touchmove.passive="onTouchMove"
          @touchend="onTouchEnd"
          @touchcancel="onTouchEnd"
        >
          <span
            v-if="swipeOffset"
            class="rotta-swipe-reply"
            :style="swipeHintStyle"
            :aria-label="$t('ROTTA_MESSAGE.SWIPE_REPLY')"
            role="img"
          >
            <span class="i-lucide-reply size-4" aria-hidden="true" />
          </span>
          <WhatsappReferral
            v-if="shouldShowWhatsappReferral"
            :referral="contentAttributes.referral"
          />
          <Component :is="componentToRender" />
          <MakeContractPill
            v-if="contextMenuEnabledOptions.makeContract"
            :message-id="Number(props.id)"
            :conversation-id="conversationId"
          />
          <!-- WhatsApp: a small chevron inside the bubble's top corner. -->
          <button
            v-if="shouldShowContextMenu && isBubble"
            type="button"
            class="rotta-bubble-menu skip-context-menu"
            :class="{ 'is-open': showContextMenu && !menuReactionsOnly }"
            :aria-label="$t('ROTTA_MESSAGE.MORE_OPTIONS')"
            :title="$t('ROTTA_MESSAGE.MORE_OPTIONS')"
            @click.stop="openContextMenuFromTrigger"
          >
            <span class="i-lucide-chevron-down size-4" aria-hidden="true" />
          </button>
          <Button
            v-if="canViewDeletedContent"
            type="button"
            faded
            slate
            xs
            icon="i-lucide-eye"
            class="rotta-deleted-content-action"
            :label="$t('CONVERSATION.VIEW_DELETED_CONTENT')"
            :is-loading="isDeletedContentLoading"
            @click.stop="viewDeletedContent"
          />
          <div
            v-if="canShowQuickReaction || (shouldShowContextMenu && isBubble)"
            class="rotta-message-actions"
            :class="{ 'is-open': showContextMenu }"
          >
            <button
              v-if="shouldShowContextMenu && isBubble"
              type="button"
              class="rotta-message-action-trigger rotta-message-action-trigger--touch"
              :class="{ 'is-open': showContextMenu && !menuReactionsOnly }"
              :aria-label="$t('CONVERSATION.HEADER.MORE_ACTIONS')"
              :title="$t('CONVERSATION.HEADER.MORE_ACTIONS')"
              @click.stop="openContextMenuFromTrigger"
            >
              <span class="i-lucide-chevron-down size-4" aria-hidden="true" />
            </button>
            <button
              v-if="canShowQuickReaction"
              type="button"
              class="rotta-quick-react"
              :class="{ 'is-open': showContextMenu && menuReactionsOnly }"
              :aria-label="$t('CONVERSATION.CONTEXT_MENU.REACT')"
              :title="$t('CONVERSATION.CONTEXT_MENU.REACT')"
              @click.stop="openQuickReactions"
            >
              <span class="i-lucide-smile-plus size-4" aria-hidden="true" />
            </button>
          </div>
        </div>
      </div>
      <MessageError
        v-if="contentAttributes.externalError || isFailed"
        class="[grid-area:meta]"
        :class="flexOrientationClass"
        :error="contentAttributes.externalError || ''"
        @retry="emit('retry')"
      />
    </div>
    <div v-if="shouldShowContextMenu" class="context-menu-wrap">
      <ContextMenu
        v-if="isBubble"
        :context-menu-position="contextMenuPosition"
        :is-open="showContextMenu"
        :enabled-options="contextMenuEnabledOptions"
        :message="payloadForContextMenu"
        :anchor-top="menuAnchorTop"
        :align-end="menuAlignEnd"
        :boundary-bottom="menuBoundaryBottom"
        :reactions-only="menuReactionsOnly"
        hide-button
        @open="openContextMenu"
        @close="closeContextMenu"
        @reply-to="handleReplyTo"
      />
    </div>
    <woot-modal
      v-if="showDeletedContentModal"
      v-model:show="showDeletedContentModal"
      :on-close="closeDeletedContentModal"
    >
      <div class="rotta-action-modal">
        <woot-modal-header
          :header-title="$t('CONVERSATION.DELETED_CONTENT_TITLE')"
        />
        <p class="whitespace-pre-wrap break-words text-sm text-n-slate-12">
          {{ deletedContent }}
        </p>
        <div class="rotta-action-modal__actions">
          <Button
            faded
            slate
            :label="$t('CONVERSATION.CONTEXT_MENU.CANCEL')"
            @click="closeDeletedContentModal"
          />
        </div>
      </div>
    </woot-modal>
  </div>
</template>

<style lang="scss">
.rotta-message-bubble-shell {
  isolation: isolate;
  /* Bubble colour, so the corner chevron can fade into it. */
  --rotta-bubble-bg: var(--bubble-in);
}

.dark .rotta-shell--incoming {
  --rotta-bubble-bg: var(--bubble-in);
}

.rotta-shell--outgoing {
  --rotta-bubble-bg: var(--bubble-out);
}

.rotta-shell--private {
  --rotta-bubble-bg: rgb(var(--solid-amber));
}

.rotta-shell--failed {
  --rotta-bubble-bg: rgb(var(--solid-red));
}

/* Swipe to reply (touch): the bubble follows the finger, a reply arrow
   appears behind it and snaps back on release. */
.rotta-message-bubble-shell {
  transition: transform 150ms var(--mac-ease, ease);
}

.rotta-message-bubble-shell.is-swiping {
  transition: none;
}

.rotta-swipe-reply {
  position: absolute;
  top: 50%;
  inset-inline-start: -2.5rem;
  display: grid;
  width: 2rem;
  height: 2rem;
  margin-top: -1rem;
  place-items: center;
  color: rgb(var(--slate-11));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: 0 0 0 0.5px var(--mac-hairline);
  transition: transform 120ms var(--mac-ease, ease);
}

/* WhatsApp's hover chevron, inside the bubble's top corner. */
.rotta-bubble-menu {
  position: absolute;
  top: 3px;
  inset-inline-end: 3px;
  z-index: 3;
  display: grid;
  width: 1.5rem;
  height: 1.5rem;
  place-items: center;
  color: rgb(var(--slate-10));
  background: var(--rotta-bubble-bg);
  border: 0;
  border-radius: 999px;
  box-shadow: -6px 2px 8px 2px var(--rotta-bubble-bg);
  opacity: 0;
  transform: translateY(-2px);
  transition:
    opacity 120ms var(--mac-ease, ease),
    transform 120ms var(--mac-ease, ease),
    color 120ms ease;
}

.rotta-message-bubble-shell:hover .rotta-bubble-menu,
.rotta-bubble-menu:focus-visible,
.rotta-bubble-menu.is-open {
  opacity: 1;
  transform: none;
}

.rotta-bubble-menu:hover,
.rotta-bubble-menu.is-open {
  color: rgb(var(--slate-12));
}

.rotta-bubble-menu:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 1px;
}

/* Photos: the chevron sits on the picture. */
.rotta-message-bubble-shell:has([data-bubble-name='image']) .rotta-bubble-menu {
  top: 8px;
  inset-inline-end: 8px;
  color: #fff;
  background: rgb(0 0 0 / 0.35);
  box-shadow: none;
}

/* Quote target: a short background flash after the scroll. */
.rotta-message--flash {
  animation: rotta-message-flash 1200ms var(--mac-ease, ease-out);
}

@keyframes rotta-message-flash {
  0%,
  45% {
    background-color: rgb(var(--blue-9) / 0.14);
  }

  100% {
    background-color: transparent;
  }
}

.rotta-message-bubble-shell--label-border
  > :is(
    .rotta-bubble-incoming,
    .rotta-bubble-outgoing,
    .left-bubble,
    .right-bubble
  ) {
  border: 1px solid var(--rotta-message-label-color);
  box-shadow: 0 0 0 1px
    color-mix(in srgb, var(--rotta-message-label-color) 18%, transparent);
}

/* Message actions live outside the bubble, in the free gutter on its open
   side, so they never cover the text. The rail touches the bubble edge (no
   gap) and lingers for a moment after the pointer leaves, so it can be
   reached comfortably. */
.rotta-message-actions {
  position: absolute;
  top: 0;
  z-index: 3;
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding-inline: 5px;
  opacity: 0;
  visibility: hidden;
  transform: translateY(2px);
  transition:
    opacity 140ms ease 450ms,
    transform 140ms ease 450ms,
    visibility 0s linear 590ms;
}

.message--incoming .rotta-message-actions {
  inset-inline-start: 100%;
}

.message--outgoing .rotta-message-actions {
  inset-inline-end: 100%;
}

.rotta-message-bubble-shell:hover .rotta-message-actions,
.rotta-message-actions:focus-within,
.rotta-message-actions.is-open {
  opacity: 1;
  visibility: visible;
  transform: none;
  transition-delay: 0s;
}

.rotta-message-action-trigger,
.rotta-quick-react {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 999px;
  color: rgb(var(--slate-11));
  background: rgb(var(--solid-1));
  box-shadow:
    0 1px 2px rgb(0 0 0 / 0.08),
    0 0 0 0.5px var(--mac-hairline);
  transition:
    color 150ms ease,
    background-color 150ms ease;
}

.rotta-message-action-trigger:hover,
.rotta-message-action-trigger.is-open,
.rotta-quick-react:hover,
.rotta-quick-react.is-open {
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-3));
}

.rotta-message-action-trigger:focus-visible,
.rotta-quick-react:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 1px;
}

/* With a pointer the menu lives in the bubble corner; touch screens keep the
   always-visible trigger beside the bubble. */
@media (hover: hover) {
  .rotta-message-action-trigger--touch {
    display: none;
  }
}

@media (hover: none) {
  .rotta-message-actions {
    opacity: 1;
    visibility: visible;
    transform: none;
  }

  .rotta-quick-react,
  .rotta-bubble-menu {
    display: none;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-message-actions,
  .rotta-message-action-trigger,
  .rotta-quick-react,
  .rotta-bubble-menu,
  .rotta-message-bubble-shell,
  .rotta-swipe-reply {
    transition: none;
  }

  .rotta-message--flash {
    animation: none;
    background-color: rgb(var(--blue-9) / 0.1);
  }
}
</style>

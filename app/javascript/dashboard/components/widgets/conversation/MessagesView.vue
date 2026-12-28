<script>
import { ref, provide, useTemplateRef } from 'vue';
import { useElementSize } from '@vueuse/core';
// composable
import { useLabelSuggestions } from 'dashboard/composables/useLabelSuggestions';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';

// components
import ReplyBox from './ReplyBox.vue';
import MessageList from 'next/message/MessageList.vue';
import ConversationLabelSuggestion from './conversation/LabelSuggestion.vue';
import Banner from 'dashboard/components/ui/Banner.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PersonBar from 'dashboard/components-next/RottaPerson/PersonBar.vue';
import PaperBar from 'dashboard/components-next/RottaHub/PaperBar.vue';
import LinkedMoveBar from 'dashboard/components-next/RottaLinked/LinkedMoveBar.vue';
import ResizableEditorWrapper from './ResizableEditorWrapper.vue';
import ReferralBubble from 'dashboard/components-next/Conversation/ReferralBubble.vue';

// stores and apis
import { mapGetters } from 'vuex';

// mixins
import inboxMixin, { INBOX_FEATURES } from 'shared/mixins/inboxMixin';

// utils
import { emitter } from 'shared/helpers/mitt';
import { getTypingUsersText } from '../../../helper/commons';
import { calculateScrollTop } from './helpers/scrollTopCalculationHelper';
import { LocalStorage } from 'shared/helpers/localStorage';
import {
  filterDuplicateSourceMessages,
  getReadMessages,
  hasUnreadIncomingMessage,
  getUnreadMessages,
} from 'dashboard/helper/conversationHelper';

// constants
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { REPLY_POLICY } from 'shared/constants/links';
import wootConstants, {
  META_RESTRICTION_STATUS_URL,
} from 'dashboard/constants/globals';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import {
  getLiveMessageAction,
  holdReadingPlace,
  isNearBottom as isMessagePanelNearBottom,
  watchMessagePanelSize,
} from './helpers/liveMessageScrollHelper';

// Time a jump to a quoted message takes to leave the end of the conversation.
const JUMP_MS = 1000;
// Time a turn of the wheel, or a flick, takes to leave the end.
const LEAVING_MS = 300;
// Who went up only a little is reading too: just the very end counts as back.
const BACK_AT_END = 4;
const UP_KEYS = ['PageUp', 'ArrowUp', 'Home'];

export default {
  components: {
    MessageList,
    ReplyBox,
    Banner,
    ConversationLabelSuggestion,
    Icon,
    PersonBar,
    PaperBar,
    LinkedMoveBar,
    Spinner,
    ResizableEditorWrapper,
    ReferralBubble,
  },
  mixins: [inboxMixin],
  setup() {
    const conversationPanelRef = ref(null);
    const resizableEditorWrapperRef = ref(null);
    const messagesViewRef = useTemplateRef('messagesViewRef');
    const topBannerRef = useTemplateRef('topBannerRef');
    const { height: containerHeight } = useElementSize(messagesViewRef);
    const { height: topBannerHeight } = useElementSize(topBannerRef);

    const {
      captainTasksEnabled,
      isLabelSuggestionFeatureEnabled,
      getLabelSuggestions,
    } = useLabelSuggestions();

    provide('contextMenuElementTarget', conversationPanelRef);

    return {
      captainTasksEnabled,
      getLabelSuggestions,
      isLabelSuggestionFeatureEnabled,
      conversationPanelRef,
      resizableEditorWrapperRef,
      messagesViewRef,
      topBannerRef,
      containerHeight,
      topBannerHeight,
    };
  },
  data() {
    return {
      isLoadingPrevious: true,
      conversationPanel: null,
      hasUserScrolled: false,
      isProgrammaticScroll: false,
      messageSentSinceOpened: false,
      labelSuggestions: [],
      hasNewMessages: false,
      newMessagesCount: 0,
      isAwayFromBottom: false,
      pendingScrollTop: 0,
      scrollFrameId: null,
      historyLoadPromise: null,
      jumpedAt: 0,
      // Last time the person asked to go up, and where the finger was.
      leftAt: 0,
      touchY: null,
      // Where the code last put the panel. Still there means nobody scrolled.
      placedAt: null,
      // The person clicked something in the messages of this conversation.
      touched: false,
      stopWatchingSize: null,
    };
  },

  computed: {
    ...mapGetters({
      currentChat: 'getSelectedChat',
      currentUserId: 'getCurrentUserID',
      listLoadingStatus: 'getAllMessagesLoaded',
      currentAccountId: 'getCurrentAccountId',
      isMetaMessageSendingDisabled: 'globalConfig/isMetaMessageSendingDisabled',
    }),
    isOpen() {
      return this.currentChat?.status === wootConstants.STATUS_TYPE.OPEN;
    },
    shouldShowLabelSuggestions() {
      return (
        this.isOpen &&
        this.captainTasksEnabled &&
        this.isLabelSuggestionFeatureEnabled &&
        !this.messageSentSinceOpened
      );
    },
    clientContact() {
      const sender = this.currentChat.meta?.sender;
      const contact = this.$store.getters['contacts/getContact']?.(sender?.id);
      return contact?.id ? contact : sender || {};
    },
    clientName() {
      return (
        this.clientContact.name || this.currentChat.meta?.sender?.name || ''
      );
    },
    inboxId() {
      return this.currentChat.inbox_id;
    },
    inbox() {
      return this.$store.getters['inboxes/getInbox'](this.inboxId);
    },
    typingUsersList() {
      const userList = this.$store.getters[
        'conversationTypingStatus/getUserList'
      ](this.currentChat.id);
      return userList;
    },
    isAnyoneTyping() {
      const userList = this.typingUsersList;
      return userList.length !== 0;
    },
    typingUserNames() {
      const userList = this.typingUsersList;
      if (this.isAnyoneTyping) {
        if (
          userList.some(
            user => user.type === 'Contact' || user.type === 'contact'
          )
        ) {
          return 'digitando...';
        }
        const [i18nKey, params] = getTypingUsersText(userList);
        return this.$t(i18nKey, params);
      }

      return '';
    },
    getMessages() {
      const messages = this.currentChat.messages || [];
      // UAZAPI/Rotta conversations use Chatwoot's API inbox type. They can
      // receive a blank persistence stub before the renderable WhatsApp echo.
      if (this.isAWhatsAppChannel || this.isAPIInbox) {
        return filterDuplicateSourceMessages(messages);
      }
      return messages;
    },
    referralData() {
      return this.currentChat?.additional_attributes?.referral || null;
    },
    readMessages() {
      return getReadMessages(
        this.getMessages,
        this.currentChat.agent_last_seen_at
      );
    },
    unReadMessages() {
      if (!hasUnreadIncomingMessage(this.currentChat)) return [];

      return getUnreadMessages(
        this.getMessages,
        this.currentChat.agent_last_seen_at
      );
    },
    shouldShowSpinner() {
      return (
        (this.currentChat && this.currentChat.dataFetched === undefined) ||
        (!this.listLoadingStatus && this.isLoadingPrevious)
      );
    },
    // Check there is a instagram inbox exists with the same instagram_id
    hasDuplicateInstagramInbox() {
      const instagramId = this.inbox.instagram_id;
      const { additional_attributes: additionalAttributes = {} } = this.inbox;
      const instagramInbox =
        this.$store.getters['inboxes/getInstagramInboxByInstagramId'](
          instagramId
        );

      return (
        this.inbox.channel_type === INBOX_TYPES.FB &&
        additionalAttributes.type === 'instagram_direct_message' &&
        instagramInbox
      );
    },
    isInstagramRestrictionBannerVisible() {
      return this.isMetaMessageSendingDisabled && this.isAnInstagramChannel;
    },
    instagramRestrictionStatusUrl() {
      return META_RESTRICTION_STATUS_URL;
    },
    replyWindowBannerMessage() {
      if (this.isAWhatsAppChannel) {
        return this.$t('CONVERSATION.TWILIO_WHATSAPP_CAN_REPLY');
      }
      if (this.isAPIInbox) {
        const { additional_attributes: additionalAttributes = {} } = this.inbox;
        if (additionalAttributes) {
          const {
            agent_reply_time_window_message: agentReplyTimeWindowMessage,
            agent_reply_time_window: agentReplyTimeWindow,
          } = additionalAttributes;
          return (
            agentReplyTimeWindowMessage ||
            this.$t('CONVERSATION.API_HOURS_WINDOW', {
              hours: agentReplyTimeWindow,
            })
          );
        }
        return '';
      }
      return this.$t('CONVERSATION.CANNOT_REPLY');
    },
    replyWindowLink() {
      if (this.isAFacebookInbox || this.isAnInstagramChannel) {
        return REPLY_POLICY.FACEBOOK;
      }
      if (this.isAWhatsAppCloudChannel) {
        return REPLY_POLICY.WHATSAPP_CLOUD;
      }
      if (this.isATiktokChannel) {
        return REPLY_POLICY.TIKTOK;
      }
      if (!this.isAPIInbox) {
        return REPLY_POLICY.TWILIO_WHATSAPP;
      }
      return '';
    },
    replyWindowLinkText() {
      if (
        this.isAWhatsAppChannel ||
        this.isAFacebookInbox ||
        this.isAnInstagramChannel
      ) {
        return this.$t('CONVERSATION.24_HOURS_WINDOW');
      }
      if (this.isATiktokChannel) {
        return this.$t('CONVERSATION.48_HOURS_WINDOW');
      }
      if (!this.isAPIInbox) {
        return this.$t('CONVERSATION.TWILIO_WHATSAPP_24_HOURS_WINDOW');
      }
      return '';
    },
    unreadMessageCount() {
      return hasUnreadIncomingMessage(this.currentChat)
        ? Number(this.currentChat.unread_count || 0)
        : 0;
    },
    unreadMessageLabel() {
      const count =
        this.unreadMessageCount > 9 ? '9+' : this.unreadMessageCount;
      const label =
        this.unreadMessageCount > 1
          ? 'CONVERSATION.UNREAD_MESSAGES'
          : 'CONVERSATION.UNREAD_MESSAGE';
      return `${count} ${this.$t(label)}`;
    },
    inboxSupportsReplyTo() {
      const incoming = this.inboxHasFeature(INBOX_FEATURES.REPLY_TO);
      const outgoing =
        this.inboxHasFeature(INBOX_FEATURES.REPLY_TO_OUTGOING) &&
        !this.is360DialogWhatsAppChannel;

      return { incoming, outgoing };
    },
  },

  watch: {
    currentChat(newChat, oldChat) {
      if (newChat.id === oldChat.id) {
        return;
      }
      this.fetchAllAttachmentsFromCurrentChat();
      this.fetchSuggestions();
      this.messageSentSinceOpened = false;
      this.hasNewMessages = false;
      this.newMessagesCount = 0;
      this.hasUserScrolled = false;
      this.leftAt = 0;
      this.touched = false;
      this.resetReplyEditorHeight();
      this.$nextTick(() => {
        this.scrollToLatestOnOpen();
        this.loadAllPreviousMessages();
      });
    },
    'currentChat.messages.length'(newLength, oldLength) {
      this.handleLiveMessageBatch(newLength, oldLength);
    },
    'currentChat.dataFetched'(dataFetched) {
      if (dataFetched) {
        this.$nextTick(() => {
          if (!this.hasUserScrolled) this.scrollToLatestOnOpen();
          this.loadAllPreviousMessages();
        });
      }
    },
  },

  created() {
    emitter.on(BUS_EVENTS.SCROLL_TO_MESSAGE, this.onScrollToMessage);
    // when a message is sent we set the flag to true this hides the label suggestions,
    // until the chat is changed and the flag is reset in the watch for currentChat
    emitter.on(BUS_EVENTS.MESSAGE_SENT, () => {
      this.messageSentSinceOpened = true;
    });
  },

  mounted() {
    this.addScrollListener();
    this.stopWatchingSize = watchMessagePanelSize(
      this.conversationPanel,
      this.keepLatestInView
    );
    this.fetchAllAttachmentsFromCurrentChat();
    this.fetchSuggestions();
    this.$nextTick(() => this.loadAllPreviousMessages());
  },

  unmounted() {
    this.removeBusListeners();
    this.removeScrollListener();
    this.stopWatchingSize?.();
  },

  methods: {
    async fetchSuggestions() {
      // start empty, this ensures that the label suggestions are not shown
      this.labelSuggestions = [];

      if (this.isLabelSuggestionDismissed()) {
        return;
      }

      // Early exit if conversation already has labels - no need to suggest more
      const existingLabels = this.currentChat?.labels || [];
      if (existingLabels.length > 0) return;

      if (!this.captainTasksEnabled || !this.isLabelSuggestionFeatureEnabled) {
        return;
      }

      this.labelSuggestions = await this.getLabelSuggestions();

      // Once labels are fetched, keep the view at the latest message.
      // but we need to wait for the DOM to be updated
      // so we use the nextTick method
      this.$nextTick(() => {
        // this param is added to route, telling the UI to navigate to the message
        // it is triggered by the SCROLL_TO_MESSAGE method
        // see setActiveChat on ConversationView.vue for more info
        const { messageId } = this.$route.query;

        // only trigger the scroll to bottom if the user has not scrolled
        // and there's no active messageId that is selected in view
        if (!messageId && !this.hasUserScrolled) {
          this.scrollToLatestOnOpen();
        }
      });
    },
    isLabelSuggestionDismissed() {
      return LocalStorage.getFlag(
        LOCAL_STORAGE_KEYS.DISMISSED_LABEL_SUGGESTIONS,
        this.currentAccountId,
        this.currentChat.id
      );
    },
    fetchAllAttachmentsFromCurrentChat() {
      this.$store.dispatch('fetchAllAttachments', this.currentChat.id);
    },
    removeBusListeners() {
      emitter.off(BUS_EVENTS.SCROLL_TO_MESSAGE, this.onScrollToMessage);
    },
    onScrollToMessage({ messageId = '', sentHere = false } = {}) {
      // A label, a read receipt or a new message never pulls down who is
      // reading above. What the person sends from here does.
      if (!messageId && !sentHere && this.hasUserScrolled) return;
      this.$nextTick(() => {
        if (sentHere) {
          this.scrollToLatest();
          return;
        }
        const messageElement = document.getElementById('message' + messageId);
        if (messageElement) {
          this.isProgrammaticScroll = true;
          this.jumpedAt = Date.now();
          this.touched = true;
          messageElement.scrollIntoView({ behavior: 'smooth' });
          this.fetchPreviousMessages();
        } else {
          this.scrollToBottom();
        }
      });
    },
    addScrollListener() {
      this.conversationPanel = this.$el.querySelector('.conversation-panel');
      const passive = { passive: true };
      this.conversationPanel.addEventListener('scroll', this.handleScroll);
      this.conversationPanel.addEventListener('pointerdown', this.markTouched);
      this.conversationPanel.addEventListener('keydown', this.onKey);
      this.conversationPanel.addEventListener('wheel', this.onWheel, passive);
      this.conversationPanel.addEventListener(
        'touchstart',
        this.onTouchStart,
        passive
      );
      this.conversationPanel.addEventListener(
        'touchmove',
        this.onTouchMove,
        passive
      );
      this.$nextTick(() => this.scrollToLatestOnOpen());
      this.isLoadingPrevious = false;
    },
    removeScrollListener() {
      this.conversationPanel?.removeEventListener('scroll', this.handleScroll);
      this.conversationPanel?.removeEventListener(
        'pointerdown',
        this.markTouched
      );
      this.conversationPanel?.removeEventListener('keydown', this.onKey);
      this.conversationPanel?.removeEventListener('wheel', this.onWheel);
      this.conversationPanel?.removeEventListener(
        'touchstart',
        this.onTouchStart
      );
      this.conversationPanel?.removeEventListener(
        'touchmove',
        this.onTouchMove
      );
      if (this.scrollFrameId !== null) {
        (window.cancelAnimationFrame || window.clearTimeout)(
          this.scrollFrameId
        );
        this.scrollFrameId = null;
      }
    },
    markTouched() {
      this.touched = true;
    },
    // The person asked to go up: from here on nothing brings the end back, not
    // even while the first pixels are still close to it.
    leaveEnd() {
      const { scrollHeight, clientHeight } = this.conversationPanel;
      if (scrollHeight <= clientHeight) return;
      this.leftAt = Date.now();
      this.hasUserScrolled = true;
    },
    onWheel({ deltaY, ctrlKey }) {
      if (deltaY < 0 && !ctrlKey) this.leaveEnd();
    },
    onKey({ key }) {
      if (UP_KEYS.includes(key)) this.leaveEnd();
    },
    onTouchStart({ touches }) {
      this.touchY = touches[0]?.clientY ?? null;
    },
    onTouchMove({ touches }) {
      const y = touches[0]?.clientY;
      if (this.touchY !== null && y > this.touchY) this.leaveEnd();
      this.touchY = y ?? null;
    },
    isNearBottom(threshold = 96) {
      return isMessagePanelNearBottom(this.conversationPanel, threshold);
    },
    handleLiveMessageBatch(newLength, oldLength) {
      if (!this.conversationPanel || !this.currentChat?.id) {
        return;
      }

      if (this.isLoadingPrevious) {
        const putBack = holdReadingPlace(
          this.conversationPanel,
          this.currentChat.messages
        );
        this.$nextTick(() => {
          putBack();
          if (!this.hasUserScrolled) {
            this.placedAt = this.conversationPanel?.scrollTop;
          }
        });
        return;
      }

      const action = getLiveMessageAction({
        newLength,
        oldLength,
        isLoadingPrevious: this.isLoadingPrevious,
        wasNearBottom: this.isNearBottom(),
      });

      if (action.type === 'ignore') return;

      this.$nextTick(() => {
        if (this.isLoadingPrevious) return;

        if (action.type === 'scroll') {
          this.scrollToLatest();
          return;
        }

        this.hasNewMessages = true;
        this.newMessagesCount += action.addedMessages;
      });
    },
    scrollToLatest() {
      if (!this.conversationPanel) return;

      this.isProgrammaticScroll = true;
      this.conversationPanel.scrollTop = this.conversationPanel.scrollHeight;
      this.placedAt = this.conversationPanel.scrollTop;
      this.hasNewMessages = false;
      this.newMessagesCount = 0;
      this.isAwayFromBottom = false;
      this.hasUserScrolled = false;
      this.leftAt = 0;
      this.$nextTick(() => {
        this.isProgrammaticScroll = false;
      });
    },
    scrollToLatestOnOpen() {
      if (this.$route?.query?.messageId) return;
      this.scrollToLatest();
    },
    // Who is at the end stays at the end. Who scrolled up is left alone, and so
    // is who opened a text longer than the screen, to read it from the start.
    keepLatestInView() {
      if (this.hasUserScrolled || this.isLoadingPrevious) return;
      if (Date.now() - this.jumpedAt < JUMP_MS) return;
      if (this.isNearBottom(1)) return;
      const { clientHeight } = this.conversationPanel;
      if (this.touched && !this.isNearBottom(clientHeight)) return;
      this.scrollToLatestOnOpen();
    },
    scrollToBottom() {
      this.isProgrammaticScroll = true;
      let relevantMessages = [];

      // label suggestions are not part of the messages list
      // so we need to handle them separately
      let labelSuggestions =
        this.conversationPanel.querySelector('.label-suggestion');

      // if there are unread messages, scroll to the first unread message
      if (this.unreadMessageCount > 0) {
        // capturing only the unread messages
        relevantMessages =
          this.conversationPanel.querySelectorAll('.message--unread');
      } else if (labelSuggestions) {
        // when scrolling to the bottom, the label suggestions is below the last message
        // so we scroll there if there are no unread messages
        // Unread messages always take the highest priority
        relevantMessages = [labelSuggestions];
      } else {
        // if there are no unread messages or label suggestion, scroll to the last message
        // capturing last message from the messages list
        relevantMessages = Array.from(
          this.conversationPanel.querySelectorAll('.message--read')
        ).slice(-1);
      }

      this.conversationPanel.scrollTop = calculateScrollTop(
        this.conversationPanel.scrollHeight,
        this.$el.scrollHeight,
        relevantMessages
      );
    },
    /* eslint-disable no-await-in-loop */
    async loadAllPreviousMessages() {
      if (
        this.historyLoadPromise ||
        this.isLoadingPrevious ||
        !this.conversationPanel ||
        !this.currentChat?.id ||
        this.currentChat.dataFetched !== true ||
        !Array.isArray(this.currentChat.messages) ||
        !this.currentChat.messages.length ||
        this.currentChat.allMessagesLoaded
      ) {
        return;
      }

      const conversationId = this.currentChat.id;
      const loadHistory = async () => {
        this.isLoadingPrevious = true;
        let hasMoreMessages = true;
        let previousFirstMessageId = null;

        try {
          while (hasMoreMessages && this.currentChat?.id === conversationId) {
            const firstMessageId = this.currentChat.messages?.[0]?.id;
            if (!firstMessageId || firstMessageId === previousFirstMessageId) {
              break;
            }

            previousFirstMessageId = firstMessageId;
            const messageCountBefore = this.currentChat.messages.length;
            hasMoreMessages = await this.$store.dispatch(
              'fetchPreviousMessages',
              {
                conversationId,
                before: firstMessageId,
              }
            );
            await new Promise(resolve => {
              this.$nextTick(resolve);
            });

            // The agent may have left the conversation while it loaded.
            if (
              hasMoreMessages !== true ||
              this.currentChat?.id !== conversationId ||
              (this.currentChat.messages?.length || 0) <= messageCountBefore
            ) {
              break;
            }
          }
        } finally {
          this.isLoadingPrevious = false;
        }
      };

      this.historyLoadPromise = loadHistory();
      try {
        await this.historyLoadPromise;
      } finally {
        this.historyLoadPromise = null;
        if (this.currentChat?.id !== conversationId) {
          this.$nextTick(() => this.loadAllPreviousMessages());
        } else if (!this.hasUserScrolled) {
          this.$nextTick(() => this.scrollToLatestOnOpen());
        }
      }
    },
    /* eslint-enable no-await-in-loop */

    async fetchPreviousMessages(scrollTop = 0) {
      const shouldLoadMoreMessages =
        this.currentChat.dataFetched === true &&
        !this.listLoadingStatus &&
        !this.isLoadingPrevious;

      if (
        scrollTop < 100 &&
        !this.isLoadingPrevious &&
        shouldLoadMoreMessages &&
        this.currentChat.messages?.[0]?.id
      ) {
        this.isLoadingPrevious = true;
        try {
          await this.$store.dispatch('fetchPreviousMessages', {
            conversationId: this.currentChat.id,
            before: this.currentChat.messages[0].id,
          });
        } catch (error) {
          // Ignore Error
        } finally {
          this.isLoadingPrevious = false;
          this.$nextTick(() => this.loadAllPreviousMessages());
        }
      }
    },

    handleScroll(e) {
      this.pendingScrollTop = e.target.scrollTop;
      if (this.scrollFrameId !== null) return;

      const scheduleFrame = window.requestAnimationFrame || window.setTimeout;
      this.scrollFrameId = scheduleFrame(() => {
        this.scrollFrameId = null;
        const scrollTop = this.pendingScrollTop;

        const isLeaving = Date.now() - this.leftAt < LEAVING_MS;
        const isAtEnd = this.isNearBottom(
          this.hasUserScrolled ? BACK_AT_END : undefined
        );

        if (isLeaving) {
          this.isProgrammaticScroll = false;
        } else if (this.isProgrammaticScroll || isAtEnd) {
          this.isProgrammaticScroll = false;
          this.hasUserScrolled = false;
        } else if (scrollTop !== this.placedAt) {
          // Otherwise the end grew before this frame: a photo, a link card.
          this.hasUserScrolled = true;
        }
        if (this.isNearBottom()) {
          this.hasNewMessages = false;
          this.newMessagesCount = 0;
        }
        this.isAwayFromBottom = !this.isNearBottom(320);
        emitter.emit(BUS_EVENTS.ON_MESSAGE_LIST_SCROLL);
        this.fetchPreviousMessages(scrollTop);
      });
    },

    async handleMessageRetry(message) {
      if (!message) return;
      const payload = useSnakeCase(message);
      await this.$store.dispatch('sendMessageWithData', payload);
    },
    toggleReplyEditorSize() {
      this.resizableEditorWrapperRef?.toggleEditorExpand?.();
    },
    resetReplyEditorHeight() {
      this.resizableEditorWrapperRef?.resetEditorHeight?.();
    },
  },
};
</script>

<template>
  <div
    ref="messagesViewRef"
    class="flex flex-col justify-between flex-grow h-full min-w-0 m-0"
  >
    <div ref="topBannerRef">
      <Banner
        v-if="isInstagramRestrictionBannerVisible"
        color-scheme="warning"
        class="mx-2 mt-2 min-h-12 !h-auto rounded-lg"
        :banner-message="$t('CONVERSATION.INSTAGRAM_RESTRICTION_BANNER')"
        :href-link="instagramRestrictionStatusUrl"
        :href-link-text="$t('CONVERSATION.INSTAGRAM_RESTRICTION_STATUS_LINK')"
      />
      <Banner
        v-if="!currentChat.can_reply"
        color-scheme="alert"
        class="mx-2 mt-2 overflow-hidden rounded-lg"
        :banner-message="replyWindowBannerMessage"
        :href-link="replyWindowLink"
        :href-link-text="replyWindowLinkText"
      />
      <Banner
        v-if="hasDuplicateInstagramInbox"
        color-scheme="alert"
        class="mx-2 mt-2 overflow-hidden rounded-lg"
        :banner-message="$t('CONVERSATION.OLD_INSTAGRAM_INBOX_REPLY_BANNER')"
      />
    </div>
    <MessageList
      ref="conversationPanelRef"
      class="conversation-panel flex-shrink flex-grow basis-px flex flex-col overflow-y-auto relative h-full m-0 pb-4"
      :current-user-id="currentUserId"
      :first-unread-id="unReadMessages[0]?.id"
      :is-an-email-channel="isAnEmailChannel"
      :inbox-supports-reply-to="inboxSupportsReplyTo"
      :messages="getMessages"
      @retry="handleMessageRetry"
    >
      <template #beforeAll>
        <transition name="slide-up">
          <!-- eslint-disable-next-line vue/require-toggle-inside-transition -->
          <li
            class="min-h-[4rem] flex flex-shrink-0 flex-grow-0 items-center flex-auto justify-center max-w-full mt-0 mr-0 mb-1 ml-0 relative first:mt-auto last:mb-0"
          >
            <Spinner v-if="shouldShowSpinner" class="text-n-brand" />
          </li>
        </transition>
        <ReferralBubble v-if="referralData" :referral="referralData" />
      </template>
      <template #unreadBadge>
        <li
          v-show="unreadMessageCount != 0"
          class="list-none flex justify-center items-center"
        >
          <span
            class="shadow-lg rounded-full bg-n-brand text-white text-xs font-medium my-2.5 mx-auto px-2.5 py-1.5"
          >
            {{ unreadMessageLabel }}
          </span>
        </li>
      </template>
      <template #after>
        <ConversationLabelSuggestion
          v-if="shouldShowLabelSuggestions"
          :suggested-labels="labelSuggestions"
          :chat-labels="currentChat.labels"
          :conversation-id="currentChat.id"
        />
      </template>
    </MessageList>
    <div class="relative flex flex-col bg-n-surface-1">
      <div
        v-if="isAnyoneTyping"
        class="absolute flex items-center w-full h-0 -top-7"
      >
        <div
          class="flex py-2 pr-4 pl-5 shadow-md rounded-full bg-white dark:bg-n-solid-3 text-n-slate-11 text-xs font-semibold my-2.5 mx-auto"
        >
          {{ typingUserNames }}
          <img
            class="w-6 ltr:ml-2 rtl:mr-2"
            src="assets/images/typing.gif"
            alt="Someone is typing"
          />
        </div>
      </div>
      <Transition name="rotta-jump">
        <button
          v-if="hasNewMessages || isAwayFromBottom"
          type="button"
          class="rotta-jump-bottom"
          data-test="jump-to-bottom"
          :aria-label="
            hasNewMessages
              ? $t('CONVERSATION.NEW_MESSAGES', { count: newMessagesCount })
              : $t('CONVERSATION.JUMP_TO_NEW_MESSAGES')
          "
          :title="$t('CONVERSATION.JUMP_TO_NEW_MESSAGES')"
          @click="scrollToLatest"
        >
          <Icon
            icon="i-lucide-chevron-down"
            class="size-5"
            aria-hidden="true"
          />
          <span
            v-if="hasNewMessages && newMessagesCount > 0"
            class="rotta-jump-bottom__badge"
          >
            {{ newMessagesCount > 99 ? '99+' : newMessagesCount }}
          </span>
        </button>
      </Transition>
      <LinkedMoveBar v-if="currentChat.id" :contact="clientContact" />
      <PersonBar
        v-if="currentChat.id"
        :conversation="currentChat"
        :name="clientName"
      />
      <PaperBar
        v-if="currentChat.id"
        :conversation="currentChat"
        :name="clientName"
      />
      <ResizableEditorWrapper
        ref="resizableEditorWrapperRef"
        :container-height="Math.max(0, containerHeight - topBannerHeight)"
      >
        <ReplyBox @toggle-editor-size="toggleReplyEditorSize" />
      </ResizableEditorWrapper>
    </div>
  </div>
</template>

<style scoped>
.rotta-jump-bottom {
  position: absolute;
  right: 1.25rem;
  bottom: calc(100% + 0.75rem);
  z-index: 20;
  display: flex;
  align-items: center;
  justify-content: center;
  width: 2.625rem;
  height: 2.625rem;
  border-radius: 999px;
  color: rgb(var(--slate-11));
  background: #fff;
  box-shadow:
    0 1px 2px rgb(11 20 26 / 0.12),
    0 4px 14px -4px rgb(11 20 26 / 0.3);
  transition:
    color 120ms ease,
    transform 120ms ease;
}

.rotta-jump-bottom:hover {
  color: rgb(var(--slate-12));
  transform: translateY(-1px);
}

.rotta-jump-bottom:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-jump-bottom__badge {
  position: absolute;
  top: -0.35rem;
  right: -0.2rem;
  min-width: 1.25rem;
  height: 1.25rem;
  padding: 0 0.3rem;
  border-radius: 999px;
  font-size: 0.6875rem;
  font-weight: 700;
  line-height: 1.25rem;
  text-align: center;
  color: #fff;
  background: #25a35a;
  box-shadow: 0 0 0 2px #fff;
}

.rotta-jump-enter-active,
.rotta-jump-leave-active {
  transition:
    opacity 140ms ease,
    transform 140ms ease;
}

.rotta-jump-enter-from,
.rotta-jump-leave-to {
  opacity: 0;
  transform: translateY(6px) scale(0.9);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-jump-enter-active,
  .rotta-jump-leave-active {
    transition: none;
  }
}

:global(.conversation-panel) {
  scrollbar-color: rgb(var(--slate-7)) transparent;
  scrollbar-width: auto;
}

:global(.conversation-panel::-webkit-scrollbar) {
  width: 0.55rem;
}

:global(.conversation-panel::-webkit-scrollbar-track) {
  background: transparent;
}

:global(.conversation-panel::-webkit-scrollbar-thumb) {
  background: rgb(var(--slate-7));
  border: 2px solid transparent;
  border-radius: 999px;
  background-clip: padding-box;
}

:global(.conversation-panel::-webkit-scrollbar-thumb:hover) {
  background: rgb(var(--slate-9));
  background-clip: padding-box;
}

.dark .rotta-jump-bottom {
  color: rgb(var(--slate-11));
  background: rgb(var(--solid-3));
}
</style>

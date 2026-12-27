<script>
import { useAlert } from 'dashboard/composables';
import { mapGetters } from 'vuex';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import ContextMenu from 'dashboard/components/ui/ContextMenu.vue';
import AddCannedModal from 'dashboard/routes/dashboard/settings/canned/AddCanned.vue';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { conversationUrl, frontendURL } from '../../../helper/URLHelper';
import {
  ACCOUNT_EVENTS,
  CONVERSATION_EVENTS,
} from '../../../helper/AnalyticsHelper/events';
import MenuItem from '../../../components/widgets/conversation/contextMenu/menuItem.vue';
import { useTrack } from 'dashboard/composables';
import NextButton from 'dashboard/components-next/button/Button.vue';
import ReportCaptainMessageDialog from './ReportCaptainMessageDialog.vue';
import { openDocMaker } from 'dashboard/helper/docMaker';

export default {
  components: {
    AddCannedModal,
    MenuItem,
    ContextMenu,
    NextButton,
    ReportCaptainMessageDialog,
  },
  props: {
    message: {
      type: Object,
      required: true,
    },
    isOpen: {
      type: Boolean,
      default: false,
    },
    enabledOptions: {
      type: Object,
      default: () => ({}),
    },
    contextMenuPosition: {
      type: Object,
      default: () => ({}),
    },
    hideButton: {
      type: Boolean,
      default: false,
    },
    anchorTop: {
      type: Number,
      default: null,
    },
    alignEnd: {
      type: Boolean,
      default: false,
    },
    boundaryBottom: {
      type: Number,
      default: null,
    },
    reactionsOnly: {
      type: Boolean,
      default: false,
    },
  },
  emits: ['open', 'close', 'replyTo'],
  setup() {
    const { getPlainText } = useMessageFormatter();

    return {
      getPlainText,
    };
  },
  data() {
    return {
      isCannedResponseModalOpen: false,
      showDeleteModal: false,
      showEditModal: false,
      showReactionModal: false,
      showForwardModal: false,
      editedContent: '',
      forwardSearch: '',
      isActionPending: false,
      quickReactions: ['👍', '❤️', '😂', '😮', '😢', '🙏'],
    };
  },
  computed: {
    ...mapGetters({
      getAccount: 'accounts/getAccount',
      currentAccountId: 'getCurrentAccountId',
      getUISettings: 'getUISettings',
      getAllConversations: 'getAllConversations',
    }),
    plainTextContent() {
      return this.getPlainText(this.messageContent);
    },
    conversationId() {
      return this.message.conversation_id ?? this.message.conversationId;
    },
    messageId() {
      return this.message.id;
    },
    messageContent() {
      return this.message.content;
    },
    contentAttributes() {
      return useSnakeCase(
        this.message.content_attributes ?? this.message.contentAttributes
      );
    },
    isStarred() {
      return !!this.message.starred;
    },
    currentReaction() {
      return this.contentAttributes?.rotta_reaction || '';
    },
    pinActionLabel() {
      if (this.contentAttributes?.rotta_pinned) {
        return this.$t('CONVERSATION.CONTEXT_MENU.UNPIN');
      }
      return this.$t('CONVERSATION.CONTEXT_MENU.PIN');
    },
    starActionLabel() {
      if (this.isStarred) {
        return this.$t('CONVERSATION.CONTEXT_MENU.UNSTAR');
      }
      return this.$t('CONVERSATION.CONTEXT_MENU.STAR');
    },
    forwardableConversations() {
      const query = this.forwardSearch.trim().toLowerCase();
      return (this.getAllConversations || [])
        .filter(
          conversation =>
            Number(conversation.id) !== Number(this.conversationId)
        )
        .filter(conversation => {
          if (!query) return true;
          return this.conversationSearchText(conversation).includes(query);
        })
        .slice(0, 40);
    },
  },
  methods: {
    async copyLinkToMessage() {
      const fullConversationURL =
        window.chatwootConfig.hostURL +
        frontendURL(
          conversationUrl({
            id: this.conversationId,
            accountId: this.currentAccountId,
          })
        );
      await copyTextToClipboard(
        `${fullConversationURL}?messageId=${this.messageId}`
      );
      useAlert(this.$t('CONVERSATION.CONTEXT_MENU.LINK_COPIED'));
      this.handleClose();
    },
    async handleCopy() {
      await copyTextToClipboard(this.plainTextContent);
      useAlert(this.$t('CONTACT_PANEL.COPY_SUCCESSFUL'));
      this.handleClose();
    },
    showCannedResponseModal() {
      useTrack(ACCOUNT_EVENTS.ADDED_TO_CANNED_RESPONSE);
      this.isCannedResponseModalOpen = true;
    },
    hideCannedResponseModal() {
      this.isCannedResponseModalOpen = false;
      this.handleClose();
    },
    handleOpen(e) {
      this.$emit('open', e);
    },
    handleClose(e) {
      this.$emit('close', e);
    },
    async handleTranslate() {
      const { locale: accountLocale } = this.getAccount(this.currentAccountId);
      const agentLocale = this.getUISettings?.locale;
      const targetLanguage = agentLocale || accountLocale || 'en';
      try {
        await this.$store.dispatch('translateMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          targetLanguage,
        });
        useTrack(CONVERSATION_EVENTS.TRANSLATE_A_MESSAGE);
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      }
      this.handleClose();
    },
    handleReplyTo() {
      this.$emit('replyTo', this.message);
      this.handleClose();
    },
    openEditModal() {
      this.handleClose();
      this.editedContent = this.plainTextContent;
      this.showEditModal = true;
    },
    closeEditModal() {
      this.showEditModal = false;
    },
    async confirmEdit() {
      if (!this.editedContent.trim() || this.isActionPending) return;

      this.isActionPending = true;
      try {
        await this.$store.dispatch('editMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          text: this.editedContent.trim(),
        });
        useAlert(this.$t('CONVERSATION.CONTEXT_MENU.EDIT_SUCCESS'));
        this.closeEditModal();
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      } finally {
        this.isActionPending = false;
      }
    },
    openReactionModal() {
      this.handleClose();
      this.showReactionModal = true;
    },
    closeReactionModal() {
      this.showReactionModal = false;
    },
    toggleQuickReaction(emoji) {
      this.handleClose();
      this.selectReaction(this.currentReaction === emoji ? '' : emoji);
    },
    async selectReaction(emoji) {
      if (this.isActionPending) return;

      this.isActionPending = true;
      try {
        await this.$store.dispatch('reactToMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          emoji,
        });
        useAlert(
          emoji
            ? this.$t('CONVERSATION.CONTEXT_MENU.REACTION_SUCCESS')
            : this.$t('CONVERSATION.CONTEXT_MENU.REACTION_REMOVED')
        );
        this.closeReactionModal();
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      } finally {
        this.isActionPending = false;
      }
    },
    async togglePin() {
      if (this.isActionPending) return;

      const pin = !this.contentAttributes?.rotta_pinned;
      this.handleClose();
      this.isActionPending = true;
      try {
        await this.$store.dispatch('pinMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          pin,
          duration: 30,
        });
        useAlert(
          pin
            ? this.$t('CONVERSATION.CONTEXT_MENU.PIN_SUCCESS')
            : this.$t('CONVERSATION.CONTEXT_MENU.UNPIN_SUCCESS')
        );
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      } finally {
        this.isActionPending = false;
      }
    },
    async toggleStar() {
      if (this.isActionPending) return;

      const starred = !this.isStarred;
      this.handleClose();
      this.isActionPending = true;
      try {
        await this.$store.dispatch('toggleMessageStar', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          starred,
        });
        useAlert(
          starred
            ? this.$t('CONVERSATION.CONTEXT_MENU.STAR_SUCCESS')
            : this.$t('CONVERSATION.CONTEXT_MENU.UNSTAR_SUCCESS')
        );
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      } finally {
        this.isActionPending = false;
      }
    },
    openForwardModal() {
      this.handleClose();
      this.forwardSearch = '';
      this.showForwardModal = true;
    },
    closeForwardModal() {
      this.showForwardModal = false;
    },
    conversationSearchText(conversation) {
      const sender = conversation?.meta?.sender || conversation?.contact || {};
      return [
        sender.name,
        sender.phone_number,
        conversation?.id,
        conversation?.display_id,
      ]
        .filter(Boolean)
        .join(' ')
        .toLowerCase();
    },
    conversationTitle(conversation) {
      const sender = conversation?.meta?.sender || conversation?.contact || {};
      return sender.name || sender.phone_number || `#${conversation.id}`;
    },
    async forwardTo(targetConversationId) {
      if (this.isActionPending) return;

      this.isActionPending = true;
      try {
        await this.$store.dispatch('forwardMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          targetConversationId,
        });
        useAlert(this.$t('CONVERSATION.CONTEXT_MENU.FORWARDED_SUCCESS'));
        this.closeForwardModal();
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      } finally {
        this.isActionPending = false;
      }
    },
    openMakeContract() {
      this.handleClose();
      const chat = this.$store.getters.getConversationById(
        this.message.conversation_id
      );
      const contact = chat?.meta?.sender;
      const opened = openDocMaker({
        type: 'contract',
        contact,
        conversationId: this.message.conversation_id,
        messageId: this.message.id,
      });
      if (!opened)
        useAlert(
          'Há um documento em preenchimento. Conclua ou feche antes de abrir outro.'
        );
    },
    openDeleteModal() {
      this.handleClose();
      this.showDeleteModal = true;
    },
    async confirmDeletion() {
      try {
        await this.$store.dispatch('deleteMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
        });
        useAlert(this.$t('CONVERSATION.SUCCESS_DELETE_MESSAGE'));
        this.handleClose();
      } catch (error) {
        useAlert(this.$t('CONVERSATION.FAIL_DELETE_MESSSAGE'));
      }
    },
    closeDeleteModal() {
      this.showDeleteModal = false;
    },
    openReportDialog() {
      this.handleClose();
      this.$refs.reportDialog?.open();
    },
  },
};
</script>

<template>
  <div class="context-menu">
    <!-- Edit text message -->
    <woot-modal
      v-if="showEditModal && enabledOptions['edit']"
      v-model:show="showEditModal"
      :on-close="closeEditModal"
    >
      <div class="rotta-action-modal">
        <woot-modal-header
          :header-title="$t('CONVERSATION.CONTEXT_MENU.EDIT_MESSAGE')"
        />
        <textarea
          v-model="editedContent"
          class="rotta-action-textarea"
          :placeholder="$t('CONVERSATION.CONTEXT_MENU.EDIT_PLACEHOLDER')"
          autofocus
          @keydown.meta.enter.prevent="confirmEdit"
          @keydown.ctrl.enter.prevent="confirmEdit"
        />
        <div class="rotta-action-modal__actions">
          <NextButton
            faded
            slate
            :label="$t('CONVERSATION.CONTEXT_MENU.CANCEL')"
            @click="closeEditModal"
          />
          <NextButton
            :label="$t('CONVERSATION.CONTEXT_MENU.SAVE')"
            :is-loading="isActionPending"
            :disabled="!editedContent.trim()"
            @click="confirmEdit"
          />
        </div>
      </div>
    </woot-modal>
    <!-- Reaction picker -->
    <woot-modal
      v-if="showReactionModal && enabledOptions['reaction']"
      v-model:show="showReactionModal"
      :on-close="closeReactionModal"
    >
      <div class="rotta-action-modal">
        <woot-modal-header
          :header-title="$t('CONVERSATION.CONTEXT_MENU.REACTION_TITLE')"
        />
        <div class="rotta-reaction-grid">
          <button
            v-for="emoji in quickReactions"
            :key="emoji"
            type="button"
            class="rotta-reaction-choice"
            :aria-label="emoji"
            @click="selectReaction(emoji)"
          >
            {{ emoji }}
          </button>
        </div>
        <NextButton
          v-if="currentReaction"
          faded
          slate
          class="mt-4 w-full"
          :label="$t('CONVERSATION.CONTEXT_MENU.REMOVE_REACTION')"
          :is-loading="isActionPending"
          @click="selectReaction('')"
        />
      </div>
    </woot-modal>
    <!-- Forward to another loaded conversation -->
    <woot-modal
      v-if="showForwardModal && enabledOptions['forward']"
      v-model:show="showForwardModal"
      :on-close="closeForwardModal"
    >
      <div class="rotta-action-modal">
        <woot-modal-header
          :header-title="$t('CONVERSATION.CONTEXT_MENU.FORWARD_TITLE')"
        />
        <input
          v-model="forwardSearch"
          class="rotta-forward-search"
          type="search"
          :placeholder="$t('CONVERSATION.CONTEXT_MENU.FORWARD_SEARCH')"
        />
        <div class="rotta-forward-list">
          <button
            v-for="conversation in forwardableConversations"
            :key="conversation.id"
            type="button"
            class="rotta-forward-item"
            :disabled="isActionPending"
            @click="forwardTo(conversation.id)"
          >
            <span class="rotta-forward-item__title truncate">
              {{ conversationTitle(conversation) }}
            </span>
            <span class="rotta-forward-item__id">{{ conversation.id }}</span>
          </button>
          <p v-if="!forwardableConversations.length" class="rotta-empty-state">
            {{ $t('CONVERSATION.CONTEXT_MENU.NO_CONVERSATIONS') }}
          </p>
        </div>
      </div>
    </woot-modal>
    <!-- Add To Canned Responses -->
    <woot-modal
      v-if="isCannedResponseModalOpen && enabledOptions['cannedResponse']"
      v-model:show="isCannedResponseModalOpen"
      :on-close="hideCannedResponseModal"
    >
      <AddCannedModal
        :response-content="plainTextContent"
        :on-close="hideCannedResponseModal"
      />
    </woot-modal>
    <!-- Confirm Deletion -->
    <woot-delete-modal
      v-if="showDeleteModal && enabledOptions['delete']"
      v-model:show="showDeleteModal"
      class="context-menu--delete-modal"
      :on-close="closeDeleteModal"
      :on-confirm="confirmDeletion"
      :title="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.TITLE')"
      :message="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.MESSAGE')"
      :confirm-text="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.DELETE')"
      :reject-text="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.CANCEL')"
    />
    <NextButton
      v-if="!hideButton"
      ghost
      slate
      sm
      icon="i-lucide-ellipsis-vertical"
      class="invisible group-hover/context-menu:visible"
      @click="handleOpen"
    />
    <ContextMenu
      v-if="isOpen && !isCannedResponseModalOpen"
      :x="contextMenuPosition.x"
      :y="contextMenuPosition.y"
      :anchor-top="anchorTop"
      :align-end="alignEnd"
      :boundary-bottom="boundaryBottom"
      @close="handleClose"
    >
      <div
        v-if="enabledOptions['reaction']"
        class="rotta-reaction-bar"
        role="toolbar"
        :aria-label="$t('CONVERSATION.CONTEXT_MENU.REACT')"
      >
        <button
          v-for="emoji in quickReactions"
          :key="emoji"
          type="button"
          class="rotta-reaction-bar__emoji"
          :class="{ 'is-active': currentReaction === emoji }"
          :aria-label="emoji"
          :aria-pressed="currentReaction === emoji"
          @click.stop="toggleQuickReaction(emoji)"
        >
          {{ emoji }}
        </button>
        <button
          type="button"
          class="rotta-reaction-bar__more"
          :aria-label="$t('CONVERSATION.CONTEXT_MENU.REACTION_TITLE')"
          :title="$t('CONVERSATION.CONTEXT_MENU.REACTION_TITLE')"
          @click.stop="openReactionModal"
        >
          <span class="i-lucide-plus size-4" aria-hidden="true" />
        </button>
      </div>
      <div v-if="!reactionsOnly" class="menu-container">
        <template v-if="enabledOptions['makeContract']">
          <button
            type="button"
            class="rotta-make-contract"
            @click.stop="openMakeContract"
          >
            <span
              class="i-lucide-file-signature rotta-make-contract__icon"
              aria-hidden="true"
            />
            <span class="rotta-make-contract__label">
              {{ $t('ROTTA_HUB.CONTRACT.MENU') }}
            </span>
          </button>
          <hr />
        </template>
        <MenuItem
          v-if="enabledOptions['replyTo']"
          :option="{
            icon: 'arrow-reply',
            label: $t('CONVERSATION.CONTEXT_MENU.REPLY_TO'),
          }"
          variant="icon"
          @click.stop="handleReplyTo"
        />
        <MenuItem
          v-if="enabledOptions['copy']"
          :option="{
            icon: 'clipboard',
            label: $t('CONVERSATION.CONTEXT_MENU.COPY'),
          }"
          variant="icon"
          @click.stop="handleCopy"
        />
        <MenuItem
          v-if="enabledOptions['reaction']"
          :option="{
            icon: 'i-lucide-smile-plus',
            label: $t('CONVERSATION.CONTEXT_MENU.REACT'),
          }"
          variant="icon"
          @click.stop="openReactionModal"
        />
        <MenuItem
          v-if="enabledOptions['edit']"
          :option="{
            icon: 'i-lucide-pencil',
            label: $t('CONVERSATION.CONTEXT_MENU.EDIT'),
          }"
          variant="icon"
          @click.stop="openEditModal"
        />
        <MenuItem
          v-if="enabledOptions['forward']"
          :option="{
            icon: 'i-lucide-forward',
            label: $t('CONVERSATION.CONTEXT_MENU.FORWARD'),
          }"
          variant="icon"
          @click.stop="openForwardModal"
        />
        <MenuItem
          v-if="enabledOptions['pin']"
          :option="{
            icon: 'i-lucide-pin',
            label: pinActionLabel,
          }"
          variant="icon"
          @click.stop="togglePin"
        />
        <MenuItem
          v-if="enabledOptions['star']"
          :option="{
            icon: 'i-lucide-star',
            label: starActionLabel,
          }"
          variant="icon"
          @click.stop="toggleStar"
        />
        <hr
          v-if="
            enabledOptions['translate'] ||
            enabledOptions['copyLink'] ||
            enabledOptions['cannedResponse']
          "
        />
        <MenuItem
          v-if="enabledOptions['translate']"
          :option="{
            icon: 'translate',
            label: $t('CONVERSATION.CONTEXT_MENU.TRANSLATE'),
          }"
          variant="icon"
          @click.stop="handleTranslate"
        />
        <hr />
        <MenuItem
          v-if="enabledOptions['copyLink']"
          :option="{
            icon: 'link',
            label: $t('CONVERSATION.CONTEXT_MENU.COPY_PERMALINK'),
          }"
          variant="icon"
          @click.stop="copyLinkToMessage"
        />
        <MenuItem
          v-if="enabledOptions['cannedResponse']"
          :option="{
            icon: 'comment-add',
            label: $t('CONVERSATION.CONTEXT_MENU.CREATE_A_CANNED_RESPONSE'),
          }"
          variant="icon"
          @click.stop="showCannedResponseModal"
        />
        <hr v-if="enabledOptions['report']" />
        <MenuItem
          v-if="enabledOptions['report']"
          :option="{
            icon: 'warning',
            label: $t('CONVERSATION.CONTEXT_MENU.REPORT_MESSAGE.LABEL'),
          }"
          variant="icon"
          @click.stop="openReportDialog"
        />
        <hr v-if="enabledOptions['delete']" />
        <MenuItem
          v-if="enabledOptions['delete']"
          :option="{
            icon: 'delete',
            label: $t('CONVERSATION.CONTEXT_MENU.DELETE'),
          }"
          variant="icon"
          @click.stop="openDeleteModal"
        />
      </div>
    </ContextMenu>
    <ReportCaptainMessageDialog
      v-if="enabledOptions['report']"
      ref="reportDialog"
      :message-id="messageId"
    />
  </div>
</template>

<style lang="scss" scoped>
.rotta-action-modal {
  @apply flex flex-col gap-4 p-1;
  min-width: min(34rem, 82vw);
}

.rotta-action-modal__actions {
  @apply flex justify-end gap-2;
}

.rotta-action-textarea,
.rotta-forward-search {
  @apply w-full rounded-lg border border-n-strong bg-n-surface-2 px-3 py-2 text-sm text-n-slate-12 outline-none;

  &:focus {
    @apply border-n-brand ring-1 ring-n-brand;
  }
}

.rotta-action-textarea {
  min-height: 7rem;
  resize: vertical;
}

.rotta-reaction-grid {
  @apply grid grid-cols-3 gap-2 sm:grid-cols-6;
}

.rotta-reaction-choice {
  @apply flex h-12 items-center justify-center rounded-lg bg-n-surface-2 text-2xl transition-colors hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand;
}

.rotta-forward-list {
  @apply flex max-h-80 flex-col gap-1 overflow-y-auto;
}

.rotta-forward-item {
  @apply flex min-w-0 items-center justify-between gap-3 rounded-lg px-3 py-2 text-left text-sm text-n-slate-12 hover:bg-n-alpha-2 disabled:opacity-50;
}

.rotta-forward-item__title {
  @apply min-w-0 flex-1 font-medium;
}

.rotta-forward-item__id {
  @apply shrink-0 text-xs text-n-slate-10;
}

.rotta-empty-state {
  @apply py-6 text-center text-sm text-n-slate-10;
}

.rotta-reaction-bar {
  @apply mb-1.5 flex w-max items-center gap-0.5 bg-n-background p-1;
  border-radius: 999px;
  border: 1px solid rgb(var(--slate-4));
  box-shadow:
    0 10px 28px -10px rgb(11 20 26 / 0.32),
    0 2px 6px rgb(11 20 26 / 0.08);
  animation: rotta-menu-in 140ms ease-out;
}

.rotta-reaction-bar__emoji,
.rotta-reaction-bar__more {
  @apply flex items-center justify-center outline-none;
  width: 2.25rem;
  height: 2.25rem;
  border-radius: 999px;
  transition:
    transform 120ms ease,
    background-color 120ms ease;
}

.rotta-reaction-bar__emoji {
  font-size: 1.4rem;
  line-height: 1;

  &:hover,
  &:focus-visible {
    transform: scale(1.18);
    background: rgb(var(--slate-3));
  }

  &.is-active {
    background: rgb(var(--slate-4));
  }
}

.rotta-reaction-bar__more {
  @apply text-n-slate-11;
  background: rgb(var(--slate-3));

  &:hover,
  &:focus-visible {
    @apply text-n-slate-12;
    background: rgb(var(--slate-5));
  }
}

// Rotta: "Fazer contrato" is the main action on a client's document, so it
// leads the menu in the hub's orange. A light sweeps across it on hover.
.rotta-make-contract {
  position: relative;
  display: flex;
  align-items: center;
  gap: 0.5rem;
  width: 100%;
  min-height: 2.25rem;
  padding: 0.4rem 0.625rem;
  overflow: hidden;
  border-radius: 9px;
  color: var(--rotta-accent-ink, #c2410c);
  background: rgb(var(--rotta-accent-rgb, 234 88 12) / 0.08);
  box-shadow: inset 0 0 0 1px rgb(var(--rotta-accent-rgb, 234 88 12) / 0.28);
  font-size: 13.5px;
  font-weight: 600;
  text-align: start;
  cursor: pointer;
  transition:
    background-color 160ms ease,
    color 160ms ease,
    box-shadow 160ms ease;

  &::after {
    content: '';
    position: absolute;
    inset: 0;
    background: linear-gradient(
      100deg,
      transparent 30%,
      rgb(255 255 255 / 0.45) 50%,
      transparent 70%
    );
    transform: translateX(-120%);
    pointer-events: none;
  }

  &:hover,
  &:focus-visible {
    color: #fff;
    background: var(--rotta-accent, #ea580c);
    box-shadow:
      inset 0 0 0 1px var(--rotta-accent, #ea580c),
      0 6px 18px -6px rgb(var(--rotta-accent-rgb, 234 88 12) / 0.7);
  }

  &:hover::after {
    transform: translateX(120%);
    transition: transform 650ms ease;
  }

  &:focus-visible {
    outline: 2px solid var(--rotta-accent, #ea580c);
    outline-offset: 2px;
  }

  @media (prefers-reduced-motion: reduce) {
    &:hover::after {
      transition: none;
      transform: translateX(-120%);
    }
  }
}

.rotta-make-contract__icon {
  width: 0.95rem;
  height: 0.95rem;
  flex-shrink: 0;
}

.rotta-make-contract__label {
  position: relative;
  z-index: 1;
}

.dark .rotta-make-contract:not(:hover):not(:focus-visible) {
  color: var(--rotta-accent-ink, #fb923c);
  background: rgb(var(--rotta-accent-rgb, 234 88 12) / 0.14);
}

.menu-container {
  @apply bg-n-background;
  min-width: 13.5rem;
  padding: 0.375rem;
  border-radius: 14px;
  border: 1px solid rgb(var(--slate-4));
  box-shadow:
    0 14px 34px -12px rgb(11 20 26 / 0.34),
    0 2px 6px rgb(11 20 26 / 0.08);
  animation: rotta-menu-in 140ms ease-out;

  :deep(.menu) {
    width: 100%;
    min-height: 2.25rem;
    padding: 0.4rem 0.625rem;
    border-radius: 9px;
    @apply text-n-slate-12;

    .menu-label {
      @apply text-[13.5px];
    }

    &:hover {
      @apply bg-n-alpha-2 text-n-slate-12;
    }
  }

  hr:first-child {
    @apply hidden;
  }

  hr {
    @apply mx-1 my-1 border-b border-solid border-n-weak;
  }
}

@keyframes rotta-menu-in {
  from {
    opacity: 0;
    transform: translateY(-4px) scale(0.98);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-reaction-bar,
  .menu-container {
    animation: none;
  }
}

.context-menu--delete-modal {
  :deep(.modal-container) {
    @apply max-w-[30rem];

    h2 {
      @apply font-medium text-base;
    }
  }
}
</style>

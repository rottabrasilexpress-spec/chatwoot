<script>
import { ref } from 'vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import FileUpload from 'vue-upload-component';
import * as ActiveStorage from 'activestorage';
import inboxMixin from 'shared/mixins/inboxMixin';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { getAllowedFileTypesByChannel } from '@chatwoot/utils';
import VideoCallButton from '../VideoCallButton.vue';
import RottaAttachMenu from './RottaAttachMenu.vue';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { mapGetters } from 'vuex';
import NextButton from 'dashboard/components-next/button/Button.vue';

export default {
  name: 'ReplyBottomPanel',
  components: { NextButton, FileUpload, VideoCallButton, RottaAttachMenu },
  mixins: [inboxMixin],
  props: {
    isNote: {
      type: Boolean,
      default: false,
    },
    onSend: {
      type: Function,
      default: () => {},
    },
    sendButtonText: {
      type: String,
      default: '',
    },
    // inbox prop is used in /mixins/inboxMixin,
    // remove this props when refactoring to composable if not needed
    // eslint-disable-next-line vue/no-unused-properties
    inbox: {
      type: Object,
      default: () => ({}),
    },
    showFileUpload: {
      type: Boolean,
      default: false,
    },
    showAudioRecorder: {
      type: Boolean,
      default: false,
    },
    onFileUpload: {
      type: Function,
      default: () => {},
    },
    toggleEmojiPicker: {
      type: Function,
      default: () => {},
    },
    toggleAudioRecorder: {
      type: Function,
      default: () => {},
    },
    isRecordingAudio: {
      type: Boolean,
      default: false,
    },
    // WhatsApp swaps send ↔ mic: nothing typed and nothing attached.
    isComposerEmpty: {
      type: Boolean,
      default: false,
    },
    // The voice-note bar has its own send button while it is open.
    isAudioRecorderVisible: {
      type: Boolean,
      default: false,
    },
    showDictation: {
      type: Boolean,
      default: false,
    },
    toggleDictation: {
      type: Function,
      default: () => {},
    },
    isDictating: {
      type: Boolean,
      default: false,
    },
    isTranscribing: {
      type: Boolean,
      default: false,
    },
    isSendDisabled: {
      type: Boolean,
      default: false,
    },
    isOnPrivateNote: {
      type: Boolean,
      default: false,
    },
    enableMultipleFileUpload: {
      type: Boolean,
      default: true,
    },
    enableWhatsAppTemplates: {
      type: Boolean,
      default: false,
    },
    enableContentTemplates: {
      type: Boolean,
      default: false,
    },
    conversationId: {
      type: Number,
      required: true,
    },
    // eslint-disable-next-line vue/no-unused-properties
    message: {
      type: String,
      default: '',
    },
    newConversationModalActive: {
      type: Boolean,
      default: false,
    },
    portalSlug: {
      type: String,
      required: true,
    },
    conversationType: {
      type: String,
      default: '',
    },
    showQuotedReplyToggle: {
      type: Boolean,
      default: false,
    },
    quotedReplyEnabled: {
      type: Boolean,
      default: false,
    },
    isEditorDisabled: {
      type: Boolean,
      default: false,
    },
  },
  emits: [
    'toggleInsertArticle',
    'selectWhatsappTemplate',
    'selectContentTemplate',
    'toggleQuotedReply',
  ],
  setup(props) {
    const { setSignatureFlagForInbox, fetchSignatureFlagFromUISettings } =
      useUISettings();

    const uploadRef = ref(false);

    const keyboardEvents = {
      '$mod+Alt+KeyA': {
        action: () => {
          // Skip if editor is disabled (e.g., WhatsApp 24-hour window expired)
          if (props.isEditorDisabled) return;

          // TODO: This is really hacky, we need to replace the file picker component with
          // a custom one, where the logic and the component markup is isolated.
          // Once we have the custom component, we can remove the hacky logic below.

          const uploadTriggerButton = document.querySelector(
            '#conversationAttachment'
          );
          if (uploadTriggerButton) uploadTriggerButton.click();
        },
        allowOnFocusedInput: true,
      },
    };

    useKeyboardEvents(keyboardEvents);

    return {
      setSignatureFlagForInbox,
      fetchSignatureFlagFromUISettings,
      uploadRef,
    };
  },
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
      uiFlags: 'integrations/getUIFlags',
    }),
    wrapClass() {
      return {
        'is-note-mode': this.isNote,
      };
    },
    showAttachButton() {
      if (this.isEditorDisabled) return false;
      return this.showFileUpload || this.isNote;
    },
    showAudioRecorderButton() {
      if (this.isEditorDisabled) return false;
      if (this.isALineChannel || this.isATiktokChannel) {
        return false;
      }
      // Disable audio recorder for safari browser as recording is not supported
      // const isSafari = /^((?!chrome|android|crios|fxios).)*safari/i.test(
      //   navigator.userAgent
      // );

      return (
        this.voiceCaptureEnabled && this.showAudioRecorder
        // !isSafari
      );
    },
    showMicInsteadOfSend() {
      if (this.isNote || this.isOnPrivateNote) return false;
      if (this.isAudioRecorderVisible || this.isRecordingAudio) return false;
      return this.showAudioRecorderButton;
    },
    // The labelled send button stays next to the microphone, like the
    // team's layout: mic on the left, a wide "Enviar" on the right.
    showSendButton() {
      return !this.isAudioRecorderVisible && !this.isRecordingAudio;
    },
    showDictationButton() {
      if (this.isEditorDisabled) return false;
      if (this.isALineChannel || this.isATiktokChannel) return false;

      return this.voiceCaptureEnabled && this.showDictation;
    },
    voiceCaptureEnabled() {
      // API/WhatsApp inboxes are the supported Rotta reply channels. Keep
      // their recorder controls available even when the account feature
      // payload is stale or missing the flag in the browser store.
      return (
        this.isFeatureEnabledonAccount(
          this.accountId,
          FEATURE_FLAGS.VOICE_RECORDER
        ) ||
        this.isAPIInbox ||
        this.isAWhatsAppChannel
      );
    },
    isInstagramDM() {
      return this.conversationType === 'instagram_direct_message';
    },
    allowedFileTypes() {
      if (this.isOnPrivateNote) {
        return getAllowedFileTypesByChannel();
      }

      let channelType = this.channelType || this.inbox?.channel_type;
      if (this.isAnInstagramChannel || this.isInstagramDM) {
        channelType = INBOX_TYPES.INSTAGRAM;
      }

      return getAllowedFileTypesByChannel({
        channelType,
        medium: this.inbox?.medium,
      });
    },
    enableDragAndDrop() {
      return !this.newConversationModalActive;
    },
    showMessageSignatureButton() {
      if (this.isEditorDisabled) return false;
      return !this.isOnPrivateNote;
    },
    sendWithSignature() {
      // channelType is sourced from inboxMixin
      return this.fetchSignatureFlagFromUISettings(this.channelType);
    },
    signatureToggleTooltip() {
      return this.sendWithSignature
        ? this.$t('CONVERSATION.FOOTER.DISABLE_SIGN_TOOLTIP')
        : this.$t('CONVERSATION.FOOTER.ENABLE_SIGN_TOOLTIP');
    },
    enableInsertArticleInReply() {
      return this.portalSlug;
    },
    isFetchingAppIntegrations() {
      return this.uiFlags.isFetching;
    },
    quotedReplyToggleTooltip() {
      return this.quotedReplyEnabled
        ? this.$t('CONVERSATION.REPLYBOX.QUOTED_REPLY.DISABLE_TOOLTIP')
        : this.$t('CONVERSATION.REPLYBOX.QUOTED_REPLY.ENABLE_TOOLTIP');
    },
  },
  mounted() {
    ActiveStorage.start();
  },
  methods: {
    toggleMessageSignature() {
      this.setSignatureFlagForInbox(this.channelType, !this.sendWithSignature);
    },
    toggleInsertArticle() {
      this.$emit('toggleInsertArticle');
    },
  },
};
</script>

<template>
  <div class="flex flex-wrap justify-between gap-2 p-3" :class="wrapClass">
    <div class="left-wrap">
      <NextButton
        v-if="!isEditorDisabled"
        v-tooltip.top-end="$t('CONVERSATION.REPLYBOX.TIP_EMOJI_ICON')"
        icon="i-ph-smiley-sticker"
        :aria-label="$t('CONVERSATION.REPLYBOX.TIP_EMOJI_ICON')"
        slate
        ghost
        sm
        @click="toggleEmojiPicker"
      />
      <RottaAttachMenu
        v-if="showAttachButton"
        :disabled="isEditorDisabled"
        :multiple="enableMultipleFileUpload"
        @upload="onFileUpload"
      />
      <!-- Kept for drag-and-drop and the Alt+A shortcut; the + menu is the
           visible entry point for attachments. -->
      <FileUpload
        v-if="showAttachButton"
        ref="uploadRef"
        class="rotta-hidden-upload"
        input-id="conversationAttachment"
        :size="4096 * 4096"
        :accept="allowedFileTypes"
        :multiple="enableMultipleFileUpload"
        :drop="enableDragAndDrop"
        :drop-directory="false"
        :data="{
          direct_upload_url: '/rails/active_storage/direct_uploads',
          direct_upload: true,
        }"
        @input-file="onFileUpload"
      >
        <span class="sr-only">
          {{ $t('CONVERSATION.REPLYBOX.TIP_ATTACH_ICON') }}
        </span>
      </FileUpload>
      <NextButton
        v-if="showDictationButton"
        v-tooltip.top-end="$t('CONVERSATION.REPLYBOX.TIP_DICTATION_ICON')"
        :icon="isDictating ? 'i-ph-stop-circle' : 'i-ph-text-aa'"
        :color="isDictating ? 'blue' : 'slate'"
        :variant="isDictating ? 'solid' : 'ghost'"
        sm
        :disabled="isTranscribing"
        :aria-label="$t('CONVERSATION.REPLYBOX.TIP_DICTATION_ICON')"
        @click="toggleDictation"
      />
      <NextButton
        v-if="showMessageSignatureButton"
        v-tooltip.top-end="signatureToggleTooltip"
        icon="i-ph-signature"
        :aria-label="signatureToggleTooltip"
        slate
        ghost
        sm
        @click="toggleMessageSignature"
      />
      <NextButton
        v-if="showQuotedReplyToggle"
        v-tooltip.top-end="quotedReplyToggleTooltip"
        icon="i-ph-quotes"
        :variant="quotedReplyEnabled ? 'solid' : 'ghost'"
        color="slate"
        sm
        :aria-pressed="quotedReplyEnabled"
        :aria-label="quotedReplyToggleTooltip"
        @click="$emit('toggleQuotedReply')"
      />
      <NextButton
        v-if="enableWhatsAppTemplates"
        v-tooltip.top-end="$t('CONVERSATION.FOOTER.WHATSAPP_TEMPLATES')"
        icon="i-ph-whatsapp-logo"
        :aria-label="$t('CONVERSATION.FOOTER.WHATSAPP_TEMPLATES')"
        slate
        ghost
        sm
        @click="$emit('selectWhatsappTemplate')"
      />
      <NextButton
        v-if="enableContentTemplates"
        v-tooltip.top-end="$t('CONTENT_TEMPLATES.MODAL.TITLE')"
        icon="i-ph-whatsapp-logo"
        :aria-label="$t('CONTENT_TEMPLATES.MODAL.TITLE')"
        slate
        ghost
        sm
        @click="$emit('selectContentTemplate')"
      />
      <VideoCallButton
        v-if="
          (isAWebWidgetInbox || isAPIInbox) &&
          !isOnPrivateNote &&
          !isEditorDisabled
        "
        :conversation-id="conversationId"
      />
      <transition name="modal-fade">
        <div
          v-show="uploadRef && uploadRef.dropActive"
          class="flex fixed top-0 right-0 bottom-0 left-0 z-20 flex-col gap-2 justify-center items-center w-full h-full text-n-slate-12 bg-modal-backdrop-light dark:bg-modal-backdrop-dark"
        >
          <fluent-icon icon="cloud-backup" size="40" />
          <h4 class="text-2xl break-words text-n-slate-12">
            {{ $t('CONVERSATION.REPLYBOX.DRAG_DROP') }}
          </h4>
        </div>
      </transition>
      <NextButton
        v-if="enableInsertArticleInReply"
        v-tooltip.top-end="$t('HELP_CENTER.ARTICLE_SEARCH.OPEN_ARTICLE_SEARCH')"
        icon="i-ph-article-ny-times"
        :aria-label="$t('HELP_CENTER.ARTICLE_SEARCH.OPEN_ARTICLE_SEARCH')"
        slate
        ghost
        sm
        @click="toggleInsertArticle"
      />
    </div>
    <div class="right-wrap">
      <NextButton
        v-if="showMicInsteadOfSend"
        v-tooltip.top-end="$t('CONVERSATION.REPLYBOX.TIP_AUDIORECORDER_ICON')"
        icon="i-ph-microphone-fill"
        teal
        md
        class="rotta-mic-send flex-shrink-0"
        data-test="audio-recorder-button"
        :aria-label="$t('CONVERSATION.REPLYBOX.TIP_AUDIORECORDER_ICON')"
        @click="toggleAudioRecorder"
      />
      <button
        v-if="showSendButton"
        type="submit"
        class="rotta-send"
        :class="{ 'rotta-send--note': isNote }"
        :disabled="isSendDisabled || isComposerEmpty"
        :aria-label="sendButtonText"
        data-test="send-button"
        @click="onSend"
      >
        <span>{{ sendButtonText }}</span>
        <span
          class="i-ph-paper-plane-right-fill size-[18px]"
          aria-hidden="true"
        />
      </button>
    </div>
  </div>
</template>

<style lang="scss" scoped>
/* macOS toolbar: the tools sit in one soft capsule; send and the
   microphone are one round accent button on the right, like WhatsApp. */
.left-wrap {
  @apply items-center flex;
  gap: 0.125rem;
  padding: 0.1875rem;
  background: rgb(var(--slate-12) / 0.045);
  border-radius: 999px;
}

.left-wrap > button,
.left-wrap :deep(.rotta-attach__trigger) {
  display: grid;
  width: 2.25rem;
  min-width: 2.25rem;
  height: 2.25rem;
  min-height: 2.25rem;
  padding: 0;
  place-items: center;
  color: rgb(var(--slate-11));
  border-radius: 999px;
  transition:
    background-color 150ms ease,
    color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.left-wrap > button :deep([class*='i-ph-']),
.left-wrap :deep(.rotta-attach__trigger [class*='i-']) {
  width: 1.25rem;
  height: 1.25rem;
}

@media (hover: hover) and (pointer: fine) {
  .left-wrap > button:hover:enabled,
  .left-wrap :deep(.rotta-attach__trigger:hover:enabled) {
    color: rgb(var(--slate-12));
    background: rgb(var(--slate-12) / 0.08);
  }
}

.left-wrap > button:active:enabled,
.left-wrap :deep(.rotta-attach__trigger:active:enabled) {
  transform: scale(0.94);
}

@media (pointer: coarse) {
  .left-wrap > button,
  .left-wrap :deep(.rotta-attach__trigger) {
    width: 2.75rem;
    min-width: 2.75rem;
    height: 2.75rem;
    min-height: 2.75rem;
  }
}

.right-wrap {
  @apply flex items-center ms-auto;
  gap: 0.5rem;
}

.right-wrap > .rotta-send {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  height: 2.75rem;
  padding: 0 1.25rem 0 1.375rem;
  font-size: 0.9375rem;
  font-weight: 600;
  color: #fff;
  white-space: nowrap;
  background: rgb(var(--teal-9));
  border-radius: 999px;
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
  transition:
    background-color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1),
    opacity 150ms ease;
}

@media (hover: hover) and (pointer: fine) {
  .right-wrap > .rotta-send:hover:enabled {
    background: rgb(var(--teal-10));
  }
}

.right-wrap > .rotta-send--note {
  color: rgb(var(--amber-12));
  background: rgb(var(--amber-9));
}

.right-wrap > .rotta-send:disabled {
  color: rgb(var(--slate-11));
  background: rgb(var(--slate-12) / 0.07);
  box-shadow: none;
  cursor: not-allowed;
}

.right-wrap > .rotta-send:focus-visible {
  outline: 2px solid var(--mac-focus, rgb(var(--brand)));
  outline-offset: 2px;
}

.right-wrap > .rotta-mic-send {
  width: 2.75rem;
  min-width: 2.75rem;
  height: 2.75rem;
  padding: 0;
  border-radius: 999px;
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
  transition:
    background-color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1),
    opacity 150ms ease;
}

.right-wrap > .rotta-mic-send {
  color: #fff;
  background: rgb(var(--teal-9));
}

@media (hover: hover) and (pointer: fine) {
  .right-wrap > .rotta-mic-send:hover {
    background: rgb(var(--teal-10));
  }
}

.right-wrap > :is(.rotta-mic-send, .rotta-send):active:enabled {
  transform: scale(0.94);
}

.right-wrap > :is(.rotta-mic-send, .rotta-send) :deep([class*='i-ph-']) {
  width: 1.375rem;
  height: 1.375rem;
}

:deep(.file-uploads) {
  label {
    @apply cursor-pointer;
  }

  &:hover button {
    @apply enabled:bg-n-slate-9/20;
  }
}

.rotta-hidden-upload {
  position: absolute !important;
  width: 1px;
  height: 1px;
  overflow: hidden;
  clip: rect(0 0 0 0);
}
</style>

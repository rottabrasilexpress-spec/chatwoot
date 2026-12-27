import { shallowMount } from '@vue/test-utils';
import { rottaAiWindow } from 'dashboard/helper/rottaAi';
import { REPLY_EDITOR_MODES } from 'dashboard/components/widgets/WootWriter/constants';
import { nextTick } from 'vue';
import { createStore } from 'vuex';
import ReplyBox from '../ReplyBox.vue';
import WhatsappTemplates from '../WhatsappTemplates/Modal.vue';
import AudioTranscriptionApi from 'dashboard/api/inbox/audioTranscription';

const CHANNELS = [
  { name: 'WhatsApp Cloud', inbox: { channel_type: 'Channel::Whatsapp' } },
  {
    name: 'Twilio WhatsApp',
    inbox: { channel_type: 'Channel::TwilioSms', medium: 'whatsapp' },
  },
  { name: 'API', inbox: { channel_type: 'Channel::Api' } },
  { name: 'Instagram', inbox: { channel_type: 'Channel::Instagram' } },
  { name: 'TikTok', inbox: { channel_type: 'Channel::Tiktok' } },
  { name: 'Facebook', inbox: { channel_type: 'Channel::FacebookPage' } },
  { name: 'Line', inbox: { channel_type: 'Channel::Line' } },
  { name: 'Telegram', inbox: { channel_type: 'Channel::Telegram' } },
  { name: 'Email', inbox: { channel_type: 'Channel::Email' } },
  { name: 'Web widget', inbox: { channel_type: 'Channel::WebWidget' } },
];

const exemptFromMessagingWindow = name =>
  ['WhatsApp Cloud', 'Twilio WhatsApp', 'API'].includes(name);

const REPLIABLE = {
  id: 1,
  inbox_id: 1,
  can_reply: true,
  status: 'open',
  meta: { sender: { id: 2 } },
  messages: [],
};

const buildStore = ({
  inbox,
  chat,
  templates,
  drafts = {},
  inboxes,
  isMetaMessageSendingDisabled = false,
  uiSettings = {},
}) =>
  createStore({
    state: {
      chat: { ...REPLIABLE, ...chat },
      replyEditorMode: REPLY_EDITOR_MODES.REPLY,
      drafts: { ...drafts },
      uiSettings: { ...uiSettings },
    },
    mutations: {
      selectChat: (s, c) => {
        s.chat = c;
      },
      setReplyEditorMode: (s, mode) => {
        s.replyEditorMode = mode;
      },
      setDraft: (s, { key, message }) => {
        s.drafts = { ...s.drafts, [key]: message };
      },
      setUISettings: (s, settings) => {
        s.uiSettings = { ...settings };
      },
    },
    actions: {
      'draftMessages/setReplyEditorMode': ({ commit }, { mode }) =>
        commit('setReplyEditorMode', mode),
      'draftMessages/set': ({ commit }, payload) => commit('setDraft', payload),
      updateUISettings: ({ commit }, { uiSettings: settings }) =>
        commit('setUISettings', settings),
    },
    getters: {
      getSelectedChat: s => s.chat,
      getCurrentUser: () => ({ id: 7, name: 'Agent', accounts: [] }),
      getCurrentAccountId: () => 1,
      getMessageSignature: () => '',
      getUISettings: s => s.uiSettings,
      getLastEmailInSelectedChat: () => null,
      'globalConfig/get': () => ({}),
      'globalConfig/isMetaMessageSendingDisabled': () =>
        isMetaMessageSendingDisabled,
      'inboxes/getInbox': () => inboxId => ({
        id: inboxId,
        ...(inboxes?.[inboxId] || inbox),
      }),
      'inboxes/getWhatsAppTemplates': () => () => templates,
      'contacts/getContact': () => () => ({}),
      'draftMessages/get': s => key => s.drafts[key] || '',
      'draftMessages/getReplyEditorMode': s => s.replyEditorMode,
      'accounts/isFeatureEnabledonAccount': () => () => false,
      'accounts/getAccount': () => () => ({}),
      'portals/allPortals': () => [],
      'integrations/getUIFlags': () => ({ isFetching: false }),
    },
  });

const mountWith = ({
  inbox,
  chat,
  templates = [{ name: 'greeting' }],
  drafts,
  inboxes,
  isMetaMessageSendingDisabled,
  uiSettings,
}) => {
  const store = buildStore({
    inbox,
    chat,
    templates,
    drafts,
    inboxes,
    isMetaMessageSendingDisabled,
    uiSettings,
  });
  const wrapper = shallowMount(ReplyBox, {
    global: {
      plugins: [store],
      mocks: { $t: key => key },
      // The bottom panel sits inside a <Transition>, which shallowMount stubs
      // without rendering its children.
      stubs: { transition: false },
    },
  });
  return { wrapper, store };
};

const topPanel = wrapper =>
  wrapper.findComponent({ name: 'ReplyTopPanel' }).props();
const bottomPanel = wrapper =>
  wrapper.findComponent({ name: 'ReplyBottomPanel' }).props();
const editor = wrapper =>
  wrapper.findComponent({ name: 'WootMessageEditor' }).props();

describe('ReplyBox', () => {
  it('keeps the Pergunte para IA open while the agent switches to a private note', async () => {
    const { wrapper } = await mountWith({});
    const panel = () => wrapper.findComponent({ name: 'ReplyTopPanel' });

    panel().vm.$emit('openConversationAi');
    await nextTick();
    expect(topPanel(wrapper).conversationAiActive).toBe(true);

    panel().vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
    await nextTick();
    expect(rottaAiWindow.open).toBe(true);

    panel().vm.$emit('openConversationAi');
    await nextTick();
    expect(topPanel(wrapper).conversationAiActive).toBe(false);
  });

  it('keeps the attached files when the open tab is clicked again', async () => {
    const { wrapper } = await mountWith({});
    const panel = wrapper.findComponent({ name: 'ReplyTopPanel' });
    const file = { resource: { filename: 'contrato.pdf' } };
    wrapper.vm.attachedFiles = [file];

    panel.vm.$emit('setReplyMode', REPLY_EDITOR_MODES.REPLY);
    await nextTick();
    expect(wrapper.vm.attachedFiles).toHaveLength(1);

    panel.vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
    await nextTick();
    expect(wrapper.vm.attachedFiles).toHaveLength(0);
  });

  describe('Instagram incident restriction', () => {
    it('opens in note mode and restores only the private-note draft', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::Instagram' },
        isMetaMessageSendingDisabled: true,
        drafts: {
          'draft-1-REPLY': 'unsent public reply',
          'draft-1-NOTE': 'incident note',
        },
      });
      await nextTick();

      expect(topPanel(wrapper).mode).toBe(REPLY_EDITOR_MODES.NOTE);
      expect(topPanel(wrapper).isReplyRestricted).toBe(true);
      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
      expect(editor(wrapper).editorId).toBe('draft-1-NOTE');
      expect(wrapper.vm.message).toBe('incident note');
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
      expect(store.getters['draftMessages/get']('draft-1-REPLY')).toBe(
        'unsent public reply'
      );
    });

    it('preserves draft ownership when switching to a restricted conversation', async () => {
      const drafts = {
        'draft-1-REPLY': 'conversation A reply',
        'draft-1-NOTE': 'conversation A note',
        'draft-2-REPLY': 'conversation B reply',
        'draft-2-NOTE': 'conversation B note',
      };
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        inboxes: {
          1: { channel_type: 'Channel::WebWidget' },
          2: { channel_type: 'Channel::Instagram' },
        },
        drafts,
        isMetaMessageSendingDisabled: true,
      });
      await nextTick();

      store.commit('selectChat', { ...REPLIABLE, id: 2, inbox_id: 2 });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-2-NOTE',
        modelValue: 'conversation B note',
      });
      Object.entries(drafts).forEach(([key, message]) => {
        expect(store.getters['draftMessages/get'](key)).toBe(message);
      });
    });
  });

  describe.each(CHANNELS)('$name', ({ name, inbox }) => {
    it('locks the composer and hides template sends when a bot owns a pending conversation', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
      });

      expect(topPanel(wrapper).isReplyRestricted).toBe(true);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(false);
      expect(bottomPanel(wrapper).enableContentTemplates).toBe(false);
      // The note composer stays usable — this is a restriction, not a lockout.
      expect(topPanel(wrapper).isEditorDisabled).toBe(false);
    });

    it('opens directly in note mode when a bot already owns the pending conversation', () => {
      const { wrapper, store } = mountWith({
        inbox,
        chat: {
          can_reply: false,
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
      expect(topPanel(wrapper).isEditorDisabled).toBe(false);
    });

    it('opens in reply mode for every other conversation', () => {
      const { wrapper, store } = mountWith({ inbox });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.REPLY
      );
    });

    it.each(['open', 'resolved', 'snoozed'])(
      'leaves the composer open when a bot owns a %s conversation',
      status => {
        const { wrapper } = mountWith({
          inbox,
          chat: {
            status,
            meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
          },
        });

        expect(topPanel(wrapper).isReplyRestricted).toBe(false);
        expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(true);
      }
    );

    it('leaves the composer open when a human owns a pending conversation', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'User' },
        },
      });

      expect(topPanel(wrapper).isReplyRestricted).toBe(false);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(true);
    });

    it('matches the existing messaging-window rule when no bot is involved', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: { can_reply: false, status: 'resolved' },
      });

      const stillRepliable = exemptFromMessagingWindow(name);
      expect(topPanel(wrapper).isReplyRestricted).toBe(!stillRepliable);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(stillRepliable);
      // WhatsApp/API disable the editor and steer to templates; everywhere
      // else the composer falls back to a usable private note.
      expect(topPanel(wrapper).isEditorDisabled).toBe(stillRepliable);
    });
  });

  it('hides the template action when the inbox has no templates synced', () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Whatsapp' },
      chat: { can_reply: false, status: 'open' },
      templates: [],
    });

    expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(false);
    expect(topPanel(wrapper).isReplyRestricted).toBe(false);
  });

  describe('drafts', () => {
    const DRAFTS = {
      'draft-1-REPLY': 'half typed reply',
      'draft-1-NOTE': 'a note',
    };

    it('loads the note draft while a bot owns the conversation', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
        drafts: DRAFTS,
      });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-1-NOTE',
        modelValue: 'a note',
      });
    });

    it('leaves the saved reply draft intact and restores it on takeover', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
        drafts: DRAFTS,
      });
      await nextTick();
      expect(store.getters['draftMessages/get']('draft-1-REPLY')).toBe(
        'half typed reply'
      );

      store.commit('selectChat', {
        ...REPLIABLE,
        status: 'open',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-1-REPLY',
        modelValue: 'half typed reply',
      });
    });
  });

  it('offers content templates on Twilio WhatsApp when no bot owns the conversation', () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::TwilioSms', medium: 'whatsapp' },
      chat: { can_reply: true, status: 'open' },
    });

    expect(bottomPanel(wrapper).enableContentTemplates).toBe(true);
  });

  describe('on selecting a conversation', () => {
    const selectChat = async chat => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
      });
      store.commit('selectChat', { ...REPLIABLE, id: 99, ...chat });
      await nextTick();
      return { wrapper, store };
    };

    it('switches to note mode when a bot owns a pending conversation', async () => {
      const { wrapper } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
    });

    it('stays in reply mode when a human owns a pending conversation', async () => {
      const { wrapper } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
    });

    it('closes an open template modal when a bot takes over the conversation', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::Whatsapp' },
      });
      wrapper
        .findComponent({ name: 'ReplyBottomPanel' })
        .vm.$emit('selectWhatsappTemplate');
      await nextTick();
      expect(wrapper.findComponent(WhatsappTemplates).props('show')).toBe(true);

      store.commit('selectChat', {
        ...REPLIABLE,
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });
      await nextTick();

      expect(wrapper.findComponent(WhatsappTemplates).props('show')).toBe(
        false
      );
    });

    it('returns to reply mode once the agent takes over', async () => {
      const { wrapper, store } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });
      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);

      store.commit('selectChat', {
        ...REPLIABLE,
        id: 99,
        status: 'open',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });
      await nextTick();

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
      expect(topPanel(wrapper).isReplyRestricted).toBe(false);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.REPLY
      );
    });

    it('keeps the agent in note mode after they chose it themselves', async () => {
      const { wrapper } = await selectChat({});
      wrapper
        .findComponent({ name: 'ReplyTopPanel' })
        .vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
      await nextTick();

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
    });

    it('mirrors the forced note mode into the draftMessages store', async () => {
      const { store } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });

      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
    });

    it('uses the browser pt-BR transcript when server transcription is unavailable', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.message = 'Mensagem anterior';
      vi.spyOn(AudioTranscriptionApi, 'create').mockRejectedValueOnce({
        response: {
          status: 403,
          data: {
            error: 'Audio transcription is not available for this account',
          },
        },
      });

      await wrapper.vm.onDictationRecording({
        name: 'dictation.webm',
        nativeTranscript: 'Olá, tudo bem?',
      });

      expect(wrapper.vm.message).toBe('Mensagem anterior\nOlá, tudo bem?');
      expect(wrapper.vm.isTranscribing).toBe(false);
    });

    it('preserves the draft when speech transcription returns no text', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.message = 'Mensagem anterior';
      vi.spyOn(AudioTranscriptionApi, 'create').mockResolvedValueOnce({
        data: { text: '' },
      });

      await wrapper.vm.onDictationRecording({ name: 'dictation.webm' });

      expect(wrapper.vm.message).toBe('Mensagem anterior');
      expect(wrapper.vm.isTranscribing).toBe(false);
    });

    it('updates the editor with the live dictation transcript before recording ends', async () => {
      const { wrapper } = mountWith({});
      wrapper.vm.message = 'Mensagem anterior';
      wrapper.vm.toggleDictation();

      wrapper.vm.onDictationTranscript('Olá, meu nome é Kelvin');

      expect(wrapper.vm.message).toBe(
        'Mensagem anterior\nOlá, meu nome é Kelvin'
      );
    });

    it('leaves the audio preview active but stops the recording state after capture', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.isRecordingAudio = true;
      wrapper.vm.onFileUpload = vi.fn();

      await wrapper.vm.onFinishRecorder({
        name: 'voice.mp3',
        type: 'audio/mpeg',
        size: 10,
        file: new File(['audio'], 'voice.mp3', { type: 'audio/mpeg' }),
      });

      expect(wrapper.vm.isRecordingAudio).toBe(false);
      expect(wrapper.vm.hasRecordedAudio).toBe(true);
      expect(wrapper.vm.showAudioRecorderEditor).toBe(true);
    });

    it('allows sending while an audio recording is still active', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.isRecordingAudio = true;
      await nextTick();

      expect(bottomPanel(wrapper).isSendDisabled).toBe(false);
    });

    it('does not enable send when recording upload failed and no attachment exists', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.hasRecordedAudio = true;
      wrapper.vm.audioFileUploadPromise = Promise.resolve(false);
      await nextTick();

      expect(bottomPanel(wrapper).isSendDisabled).toBe(true);
    });

    it('stops the active recording and waits for upload before sending', async () => {
      let resolveUpload;
      const upload = new Promise(resolve => {
        resolveUpload = resolve;
      });
      const stopRecordingAndGetFile = vi.fn().mockResolvedValue({
        name: 'voice.mp3',
      });
      const context = {
        $refs: { audioRecorderInput: { stopRecordingAndGetFile } },
        isFinalizingAudioForSend: false,
        hasRecordedAudio: true,
        attachedFiles: [{ isVoiceMessage: true }],
        audioFileUploadPromise: upload,
      };

      const ready = ReplyBox.methods.finishAudioRecordingForSend.call(context);
      expect(context.isFinalizingAudioForSend).toBe(true);
      expect(stopRecordingAndGetFile).toHaveBeenCalledOnce();

      resolveUpload(true);
      await expect(ready).resolves.toBe(true);
      expect(context.isFinalizingAudioForSend).toBe(false);
    });

    it('tells the bottom panel to swap send for mic only when the composer is empty', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      wrapper.vm.message = '';
      await nextTick();
      expect(bottomPanel(wrapper).isComposerEmpty).toBe(true);
      expect(bottomPanel(wrapper).isAudioRecorderVisible).toBe(false);

      wrapper.vm.message = 'Olá';
      await nextTick();
      expect(bottomPanel(wrapper).isComposerEmpty).toBe(false);

      wrapper.vm.message = '';
      wrapper.vm.attachedFiles = [{ resource: { name: 'a.pdf' } }];
      await nextTick();
      expect(bottomPanel(wrapper).isComposerEmpty).toBe(false);

      wrapper.vm.attachedFiles = [];
      wrapper.vm.isRecordingAudio = true;
      await nextTick();
      expect(bottomPanel(wrapper).isAudioRecorderVisible).toBe(true);
    });

    it('discarding a voice note keeps the typed draft and drops only the audio', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Api' },
      });
      const otherFile = { resource: { name: 'a.pdf' } };
      wrapper.vm.message = 'rascunho';
      wrapper.vm.isRecordingAudio = true;
      wrapper.vm.attachedFiles = [otherFile, { isVoiceMessage: true }];
      await nextTick();

      wrapper.vm.discardAudioRecording();
      await nextTick();

      expect(wrapper.vm.isRecordingAudio).toBe(false);
      expect(wrapper.vm.hasRecordedAudio).toBe(false);
      expect(wrapper.vm.showAudioRecorderEditor).toBe(false);
      expect(wrapper.vm.message).toBe('rascunho');
      expect(wrapper.vm.attachedFiles).toEqual([otherFile]);
    });

    it('shows the retry state on the bar when the voice note could not be attached', async () => {
      const showSendFailed = vi.fn();
      const context = {
        $refs: {
          audioRecorderInput: {
            stopRecordingAndGetFile: vi.fn().mockResolvedValue({}),
            showSendFailed,
          },
        },
        isFinalizingAudioForSend: false,
        hasRecordedAudio: true,
        attachedFiles: [],
        audioFileUploadPromise: Promise.resolve(false),
      };

      await expect(
        ReplyBox.methods.finishAudioRecordingForSend.call(context)
      ).resolves.toBe(false);
      expect(showSendFailed).toHaveBeenCalledOnce();
    });

    it('puts the voice bar back in retry mode when the reply was not sent', async () => {
      const showSendFailed = vi.fn();
      const base = {
        isRecordingAudio: true,
        showAudioRecorderEditor: true,
        finishAudioRecordingForSend: vi.fn().mockResolvedValue(true),
        messageVariables: [],
        $t: key => key,
        showVoiceNoteSendFailed: ReplyBox.methods.showVoiceNoteSendFailed,
      };

      // (b)/(c): confirmOnSendReply refused (button disabled, mentions open…)
      const refused = {
        ...base,
        message: '',
        $refs: { audioRecorderInput: { showSendFailed } },
        confirmOnSendReply: vi.fn(() => false),
      };
      await ReplyBox.methods.onSendReply.call(refused);
      expect(showSendFailed).toHaveBeenCalledTimes(1);

      // (a): undefined-variables dialog cancelled
      const cancelled = {
        ...base,
        message: 'Oi {{contact.unknown}}',
        $refs: {
          audioRecorderInput: { showSendFailed },
          confirmDialog: { showConfirmation: vi.fn().mockResolvedValue(false) },
        },
        confirmOnSendReply: vi.fn(() => true),
      };
      await ReplyBox.methods.onSendReply.call(cancelled);
      expect(cancelled.confirmOnSendReply).not.toHaveBeenCalled();
      expect(showSendFailed).toHaveBeenCalledTimes(2);

      // sent: the bar is left alone (clearMessage resets it)
      const sent = {
        ...base,
        message: '',
        $refs: { audioRecorderInput: { showSendFailed } },
        confirmOnSendReply: vi.fn(() => true),
      };
      await ReplyBox.methods.onSendReply.call(sent);
      expect(showSendFailed).toHaveBeenCalledTimes(2);
    });

    it('confirmOnSendReply reports false when nothing is sent', () => {
      expect(
        ReplyBox.methods.confirmOnSendReply.call({
          isReplyButtonDisabled: true,
        })
      ).toBe(false);
      expect(
        ReplyBox.methods.confirmOnSendReply.call({
          isReplyButtonDisabled: false,
          isSendingMessage: false,
          showMentions: true,
          message: '',
          attachedFiles: [],
        })
      ).toBe(false);
    });

    it('retrying a failed voice note re-uploads the kept file before sending', async () => {
      const file = {
        name: 'voice.ogg',
        type: 'audio/ogg',
        size: 10,
        file: new File(['a'], 'voice.ogg', { type: 'audio/ogg' }),
      };
      const recorder = {
        getRecordedFile: vi.fn(() => file),
        markSending: vi.fn(),
        showSendFailed: vi.fn(),
      };
      const context = {
        $refs: { audioRecorderInput: recorder },
        attachedFiles: [],
        isFinalizingAudioForSend: false,
        audioFileUploadPromise: null,
        hasVoiceAttachment: ReplyBox.methods.hasVoiceAttachment,
        onFinishRecorder: ReplyBox.methods.onFinishRecorder,
        onFileUpload: vi.fn(f => {
          context.attachedFiles.push(f);
        }),
      };

      const ready = ReplyBox.methods.retryAudioUploadForSend.call(context);
      expect(context.isFinalizingAudioForSend).toBe(true);
      await expect(ready).resolves.toBe(true);

      expect(recorder.markSending).toHaveBeenCalledOnce();
      expect(context.onFileUpload).toHaveBeenCalledWith(
        expect.objectContaining({ name: 'voice.ogg', isVoiceMessage: true })
      );
      expect(recorder.showSendFailed).not.toHaveBeenCalled();
      expect(context.isFinalizingAudioForSend).toBe(false);

      // Already attached (e.g. the dialog was cancelled): no second upload.
      await ReplyBox.methods.retryAudioUploadForSend.call(context);
      expect(context.onFileUpload).toHaveBeenCalledOnce();
    });

    it('routes a send from a stopped voice bar through the retry upload', async () => {
      const context = {
        isRecordingAudio: false,
        showAudioRecorderEditor: true,
        hasRecordedAudio: true,
        retryAudioUploadForSend: vi.fn().mockResolvedValue(true),
        finishAudioRecordingForSend: vi.fn(),
        message: '',
        messageVariables: [],
        $t: key => key,
        confirmOnSendReply: vi.fn(() => true),
        showVoiceNoteSendFailed: vi.fn(),
      };
      await ReplyBox.methods.onSendReply.call(context);
      expect(context.retryAudioUploadForSend).toHaveBeenCalledOnce();
      expect(context.finishAudioRecordingForSend).not.toHaveBeenCalled();
      expect(context.confirmOnSendReply).toHaveBeenCalledOnce();

      context.retryAudioUploadForSend.mockResolvedValueOnce(false);
      await ReplyBox.methods.onSendReply.call(context);
      expect(context.confirmOnSendReply).toHaveBeenCalledOnce();
    });

    it('closes the bar when conversion fails while a send is finalizing', () => {
      const context = {
        isFinalizingAudioForSend: true,
        resetAudioRecorderInput: vi.fn(),
        toggleAudioRecorder: vi.fn(),
        $t: key => key,
      };
      ReplyBox.methods.onRecordError.call(context, {
        error: new Error('conversion'),
      });
      expect(context.resetAudioRecorderInput).toHaveBeenCalledOnce();
      expect(context.toggleAudioRecorder).not.toHaveBeenCalled();
    });

    it('only confirms an audio send after finalizing the active recording', async () => {
      const confirmOnSendReply = vi.fn();
      const finishAudioRecordingForSend = vi.fn().mockResolvedValueOnce(true);
      const context = {
        isRecordingAudio: true,
        finishAudioRecordingForSend,
        message: '',
        messageVariables: [],
        $t: key => key,
        confirmOnSendReply,
      };

      await ReplyBox.methods.onSendReply.call(context);

      expect(finishAudioRecordingForSend).toHaveBeenCalledOnce();
      expect(confirmOnSendReply).toHaveBeenCalledOnce();
    });
  });

  describe('Rotta divergence check before sending', () => {
    const baseContext = extra => ({
      isRecordingAudio: false,
      showAudioRecorderEditor: false,
      messageVariables: [],
      $t: key => key,
      confirmOnSendReply: vi.fn(() => true),
      ...extra,
    });

    it('does not send while the check says no', async () => {
      const context = baseContext({
        message: 'Coleta no dia 20',
        passesDivergenceCheck: vi.fn().mockResolvedValue(false),
      });
      await ReplyBox.methods.onSendReply.call(context);
      expect(context.passesDivergenceCheck).toHaveBeenCalledOnce();
      expect(context.confirmOnSendReply).not.toHaveBeenCalled();
    });

    it('sends when the check passes', async () => {
      const context = baseContext({
        message: 'Coleta no dia 11',
        passesDivergenceCheck: vi.fn().mockResolvedValue(true),
      });
      await ReplyBox.methods.onSendReply.call(context);
      expect(context.confirmOnSendReply).toHaveBeenCalledOnce();
    });

    it('lets the message go when the AI fails, and skips notes', async () => {
      const api = await import('dashboard/api/rottaHub');
      const spy = vi
        .spyOn(api.default, 'divergenceCheck')
        .mockRejectedValue(new Error('down'));
      const check = ReplyBox.methods.passesDivergenceCheck;
      const context = {
        message: 'Coleta no dia 20/12',
        conversationId: 7,
        isPrivate: false,
        isAnEmailChannel: false,
        isCheckingDivergence: false,
        $refs: {},
      };
      await expect(check.call(context)).resolves.toBe(true);
      expect(spy).toHaveBeenCalledOnce();

      spy.mockClear();
      await expect(check.call({ ...context, isPrivate: true })).resolves.toBe(
        true
      );
      expect(spy).not.toHaveBeenCalled();
      spy.mockRestore();
    });

    it('asks and does not send when the agent chooses to correct', async () => {
      const api = await import('dashboard/api/rottaHub');
      const spy = vi.spyOn(api.default, 'divergenceCheck').mockResolvedValue({
        data: {
          divergences: [{ topic: 'Data', draft: 'dia 20', said: 'dia 20 não' }],
        },
      });
      const open = vi.fn().mockResolvedValue('edit');
      const context = {
        message: 'Coleta no dia 20/12',
        conversationId: 7,
        isPrivate: false,
        isAnEmailChannel: false,
        isCheckingDivergence: false,
        $refs: { divergenceAlert: { open } },
        $nextTick: vi.fn(),
      };
      const log = vi
        .spyOn(api.default, 'divergenceOverride')
        .mockResolvedValue({ data: { ok: true } });
      await expect(
        ReplyBox.methods.passesDivergenceCheck.call(context)
      ).resolves.toBe(false);
      expect(open).toHaveBeenCalledOnce();
      expect(log).not.toHaveBeenCalled();

      open.mockResolvedValue('send');
      await expect(
        ReplyBox.methods.passesDivergenceCheck.call(context)
      ).resolves.toBe(true);
      expect(log).toHaveBeenCalledWith(7, [
        { topic: 'Data', draft: 'dia 20', said: 'dia 20 não' },
      ]);

      log.mockRejectedValue(new Error('down'));
      await expect(
        ReplyBox.methods.passesDivergenceCheck.call(context)
      ).resolves.toBe(true);
      spy.mockRestore();
      log.mockRestore();
    });
  });

  it('submits one message per API attachment and uses the caption only once', () => {
    const files = [
      new File(['image'], 'foto.png', { type: 'image/png' }),
      new File(['pdf'], 'documento.pdf', { type: 'application/pdf' }),
      new File(['video'], 'video.mp4', { type: 'video/mp4' }),
    ];
    const context = {
      isAPIInbox: true,
      isPrivate: false,
      currentChat: { id: 42 },
      attachedFiles: files.map(file => ({ resource: { file } })),
      message: 'Legenda',
      globalConfig: { directUploadsEnabled: false },
      getMessageWithQuotedEmailText: message => message,
      getCopilotAcceptedMessage: () => '',
      setReplyToInPayload: ReplyBox.methods.setReplyToInPayload,
      getMessagePayload: ReplyBox.methods.getMessagePayload,
      getMultipleMessagesPayload: ReplyBox.methods.getMultipleMessagesPayload,
      sendMessageAsMultipleMessages:
        ReplyBox.methods.sendMessageAsMultipleMessages,
      sendMessage: vi.fn(),
      clearEmailField: vi.fn(),
      clearMessage: vi.fn(),
      hideEmojiPicker: vi.fn(),
    };

    ReplyBox.methods.confirmOnSendReply.call(context);

    expect(
      context.sendMessage.mock.calls.map(([payload]) => [
        payload.files,
        payload.message,
      ])
    ).toEqual([
      [[files[0]], 'Legenda'],
      [[files[1]], ''],
      [[files[2]], ''],
    ]);
  });

  it('ignores a repeated trigger for the same draft while it is sending', () => {
    let resolveSend;
    const sendMessage = vi.fn(
      () =>
        new Promise(resolve => {
          resolveSend = resolve;
        })
    );
    const context = {
      isReplyButtonDisabled: false,
      isSendingMessage: false,
      queuedSendIntent: null,
      activeSendFingerprint: '',
      showMentions: false,
      message: 'Mensagem única',
      attachedFiles: [],
      isPrivate: false,
      isATwilioWhatsAppChannel: false,
      isAWhatsAppCloudChannel: false,
      is360DialogWhatsAppChannel: false,
      isAnInstagramChannel: false,
      isATiktokChannel: false,
      getCopilotAcceptedMessage: vi.fn().mockReturnValue(''),
      getMessagePayload: vi.fn().mockReturnValue({ private: false }),
      sendMessage,
      clearEmailField: vi.fn(),
      clearMessage: vi.fn(),
      hideEmojiPicker: vi.fn(),
    };

    ReplyBox.methods.confirmOnSendReply.call(context);
    ReplyBox.methods.confirmOnSendReply.call(context);

    expect(sendMessage).toHaveBeenCalledOnce();
    resolveSend();
  });

  it('queues a new draft submitted while the previous message is sending', async () => {
    let resolveFirstSend;
    const sendMessage = vi
      .fn()
      .mockImplementationOnce(
        () =>
          new Promise(resolve => {
            resolveFirstSend = resolve;
          })
      )
      .mockResolvedValueOnce();
    const context = {
      isReplyButtonDisabled: false,
      isSendingMessage: false,
      queuedSendIntent: null,
      activeSendFingerprint: '',
      showMentions: false,
      message: 'Primeira mensagem',
      attachedFiles: [],
      isPrivate: false,
      isATwilioWhatsAppChannel: false,
      isAWhatsAppCloudChannel: false,
      is360DialogWhatsAppChannel: false,
      isAnInstagramChannel: false,
      isATiktokChannel: false,
      getCopilotAcceptedMessage: vi.fn().mockReturnValue(''),
      getMessagePayload: vi.fn(function (message) {
        return { message, private: false };
      }),
      sendMessage,
      clearEmailField: vi.fn(),
      clearMessage: vi.fn(function () {
        this.message = '';
      }),
      hideEmojiPicker: vi.fn(),
      setReplyMode: vi.fn(),
      $nextTick: callback => callback(),
      confirmOnSendReply: ReplyBox.methods.confirmOnSendReply,
    };

    ReplyBox.methods.confirmOnSendReply.call(context);
    context.message = 'Segunda mensagem';
    ReplyBox.methods.confirmOnSendReply.call(context);

    expect(sendMessage).toHaveBeenCalledTimes(1);
    expect(context.queuedSendIntent.message).toBe('Segunda mensagem');

    resolveFirstSend();
    await Promise.resolve();
    await Promise.resolve();

    expect(sendMessage).toHaveBeenCalledTimes(2);
  });

  describe('Copilot never sends to the client by itself', () => {
    const editorWith = inside => {
      const editorEl = document.createElement('div');
      const target = document.createElement('p');
      if (inside) editorEl.appendChild(target);
      return { editorEl, target };
    };
    const keyContext = ({ copilotActive = false, acceptedAt = 0 } = {}) => {
      const { editorEl, target } = editorWith(true);
      return {
        context: {
          copilot: { isActive: { value: copilotActive } },
          copilotAcceptedAt: acceptedAt,
          $refs: { messageEditor: { $el: editorEl } },
        },
        target,
      };
    };

    it('sends with Enter only from the reply editor', () => {
      const { context, target } = keyContext();
      const outside = document.createElement('input');
      const check = ReplyBox.methods.canSendFromKeyboard;

      expect(check.call(context, { target })).toBe(true);
      expect(check.call(context, { target: outside })).toBe(false);
    });

    it('ignores Enter while the Copilot is open', () => {
      const { context, target } = keyContext({ copilotActive: true });

      expect(
        ReplyBox.methods.canSendFromKeyboard.call(context, { target })
      ).toBe(false);
    });

    it('ignores Enter right after a suggestion is accepted', () => {
      const { context, target } = keyContext({ acceptedAt: Date.now() });

      expect(
        ReplyBox.methods.canSendFromKeyboard.call(context, { target })
      ).toBe(false);
    });

    it('does not send the draft behind an open Copilot', async () => {
      const confirmOnSendReply = vi.fn();
      const context = {
        copilot: { isActive: { value: true } },
        message: 'rascunho para o cliente',
        messageVariables: [],
        confirmOnSendReply,
      };

      await ReplyBox.methods.onSendReply.call(context);

      expect(confirmOnSendReply).not.toHaveBeenCalled();
    });
  });
});

describe('ReplyBox draft when leaving the conversation', () => {
  const box = extra => ({
    message: 'ainda digitando',
    draftConversationId: '42',
    draftReplyMode: 'REPLY',
    conversationIdByRoute: undefined,
    saveDraft: vi.fn(),
    ...extra,
  });
  const { saveDraftBeforeLeaving, saveCurrentDraft } = ReplyBox.methods;

  it('keeps what was typed for the conversation it belongs to', () => {
    const context = box();
    saveDraftBeforeLeaving.call(context);
    expect(context.saveDraft).toHaveBeenCalledWith('42', 'REPLY');
  });

  it('saves nothing without a conversation or a text', () => {
    const late = box();
    saveCurrentDraft.call(late);
    const empty = box({ message: '' });
    saveDraftBeforeLeaving.call(empty);
    expect(late.saveDraft).not.toHaveBeenCalled();
    expect(empty.saveDraft).not.toHaveBeenCalled();
  });
});

describe('ReplyBox attachToReply', () => {
  const file = new File(['x'], 'como-assinar.mp4', {
    type: 'video/mp4',
    lastModified: 1,
  });
  const put = context => {
    const field = {
      currentChat: { id: 7 },
      isPrivate: false,
      isEditorDisabled: false,
      showFileUpload: true,
      attachedFiles: [],
      message: '',
      addIntoEditor: vi.fn(),
      onFileUpload: vi.fn(),
      setReplyMode: vi.fn(),
      ...context,
    };
    const request = { conversationId: 7, file, caption: 'Texto', state: '' };
    ReplyBox.methods.attachToReply.call(field, request);
    return { field, request };
  };

  it('puts the caption with the file only in an empty field', () => {
    const { field, request } = put();
    expect(field.onFileUpload).toHaveBeenCalledTimes(1);
    expect(field.addIntoEditor).toHaveBeenCalledWith('Texto');
    expect(request).toMatchObject({ state: 'attached', captioned: true });

    const busy = put({ message: 'o que a pessoa escrevia' });
    expect(busy.field.onFileUpload).toHaveBeenCalledTimes(1);
    expect(busy.field.addIntoEditor).not.toHaveBeenCalled();
    expect(busy.request.captioned).toBeUndefined();
  });

  it('ignores another conversation and never repeats the file', () => {
    const other = put({ currentChat: { id: 8 } });
    expect(other.field.onFileUpload).not.toHaveBeenCalled();
    expect(other.request.state).toBe('');
    const again = put({ attachedFiles: [{ resource: { file } }] });
    expect(again.request.state).toBe('repeated');
    expect(again.field.addIntoEditor).not.toHaveBeenCalled();
  });
});

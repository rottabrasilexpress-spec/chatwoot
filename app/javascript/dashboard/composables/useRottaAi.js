import {
  computed,
  onBeforeUnmount,
  onMounted,
  reactive,
  ref,
  watch,
} from 'vue';
import { useStore } from 'dashboard/composables/store';
import CopilotThreadsAPI from 'dashboard/api/captain/copilotThreads';
import { emitter } from 'shared/helpers/mitt';

export const AI_PROGRESS_EVENT = 'rotta:ai-progress';
const PAGE = 40;
// The answer arrives by the socket; asking the server is only for when the
// socket is down.
const POLL_AFTER = 8000;
const POLL_EVERY = 5000;
const GIVE_UP = 180000;

// The private conversation with the AI about one client: its history, the
// question being answered and what the AI is doing right now.
export function useRottaAi({ conversationId, enabled }) {
  const store = useStore();
  const threadId = ref(null);
  const loading = ref(false);
  const failed = ref(false);
  const hasOlder = ref(false);
  // One question at a time for each client: { id, text, startedAt, late }.
  const requests = reactive(new Map());
  const live = reactive({ requestId: null, step: '', text: '' });
  let revision = 0;
  let timer = null;

  const recordsOf = id =>
    id ? store.getters['copilotMessages/getMessagesByThreadId'](id) : [];
  const messages = computed(() =>
    recordsOf(threadId.value).filter(
      record => record.message_type !== 'assistant_thinking'
    )
  );
  const request = computed(() => requests.get(conversationId.value) || null);
  const isAnswered = item =>
    Boolean(item?.id) &&
    recordsOf(item.threadId).some(
      record =>
        record.message_type === 'assistant' &&
        Number(record.message?.in_reply_to) === Number(item.id)
    );
  const pending = computed(
    () => Boolean(request.value) && !isAnswered(request.value)
  );
  // The question on screen before the server gives it an id.
  const outgoing = computed(() => {
    const item = request.value;
    if (!item || messages.value.some(record => record.id === item.id))
      return null;
    return item;
  });
  const progress = computed(() =>
    pending.value &&
    request.value.id &&
    Number(live.requestId) === Number(request.value.id)
      ? live
      : null
  );

  const settle = () => {
    requests.forEach((item, key) => {
      if (isAnswered(item)) requests.delete(key);
    });
    if (!requests.size) {
      window.clearInterval(timer);
      timer = null;
    }
  };
  const poll = async () => {
    settle();
    const now = Date.now();
    await Promise.all(
      [...requests.values()].map(async item => {
        if (!item.id || now - item.startedAt < POLL_AFTER) return;
        if (now - item.startedAt > GIVE_UP) item.late = true;
        try {
          await store.dispatch('copilotMessages/get', {
            threadId: item.threadId,
            afterId: item.id,
          });
        } catch {
          // The next round tries again.
        }
      })
    );
    settle();
  };
  const watchAnswer = () => {
    if (!timer) timer = window.setInterval(poll, POLL_EVERY);
  };

  const load = async () => {
    revision += 1;
    const mine = revision;
    threadId.value = null;
    failed.value = false;
    hasOlder.value = false;
    loading.value = false;
    const conversation = conversationId.value;
    if (!enabled.value || !conversation) return;
    loading.value = true;
    try {
      const { data } = await CopilotThreadsAPI.get({
        conversation_id: conversation,
        request_type: 'conversation_ai',
      });
      const id = data.payload?.[0]?.id;
      if (mine !== revision || !id) return;
      const records = await store.dispatch('copilotMessages/get', id);
      if (mine !== revision) return;
      threadId.value = id;
      hasOlder.value = records?.length === PAGE;
      const last = recordsOf(id).at(-1);
      const startedAt = Number(last?.created_at) * 1000;
      if (
        last?.message_type === 'user' &&
        !requests.has(conversation) &&
        Date.now() - startedAt < GIVE_UP
      ) {
        requests.set(conversation, {
          id: last.id,
          threadId: id,
          text: last.message?.content,
          startedAt,
        });
        watchAnswer();
      }
    } catch {
      if (mine === revision) failed.value = true;
    } finally {
      if (mine === revision) loading.value = false;
    }
  };

  const loadOlder = async () => {
    const id = threadId.value;
    const beforeId = messages.value[0]?.id;
    if (!beforeId || loading.value) return;
    loading.value = true;
    try {
      const records = await store.dispatch('copilotMessages/get', {
        threadId: id,
        beforeId,
      });
      if (id === threadId.value) hasOlder.value = records?.length === PAGE;
    } finally {
      if (id === threadId.value) loading.value = false;
    }
  };

  // Throws when the question could not be sent, so the text stays with the
  // person.
  const ask = async ({ text, deep = false, voiceSeconds = 0 }) => {
    const conversation = conversationId.value;
    const question = String(text || '').trim();
    if (!question || !conversation || pending.value) return;
    const mine = revision;
    const thread = threadId.value;
    requests.set(conversation, {
      id: null,
      threadId: thread,
      text: question,
      voiceSeconds,
      startedAt: Date.now(),
    });
    const item = requests.get(conversation);
    const params = {
      conversation_id: conversation,
      message: question,
      ...(deep && { mode: 'deep' }),
      ...(voiceSeconds && { voice_seconds: voiceSeconds }),
    };
    try {
      if (thread) {
        const record = await store.dispatch('copilotMessages/create', {
          threadId: thread,
          ...params,
        });
        item.id = record.id;
      } else {
        const created = await store.dispatch('copilotThreads/create', {
          request_type: 'conversation_ai',
          ...params,
        });
        item.threadId = created.id;
        item.id = created.copilot_message_id;
        if (mine === revision) threadId.value = created.id;
      }
      item.startedAt = Date.now();
      watchAnswer();
    } catch (error) {
      requests.delete(conversation);
      throw error;
    }
  };
  const stopWaiting = () => requests.delete(conversationId.value);

  const onProgress = data => {
    if (Number(live.requestId) !== Number(data.in_reply_to)) {
      live.requestId = data.in_reply_to;
      live.text = '';
    }
    live.step = data.step || '';
    if (data.text) live.text = data.text;
  };

  watch([conversationId, enabled], load, { immediate: true });
  watch(() => messages.value.length, settle);
  onMounted(() => emitter.on(AI_PROGRESS_EVENT, onProgress));
  onBeforeUnmount(() => {
    revision += 1;
    window.clearInterval(timer);
    emitter.off(AI_PROGRESS_EVENT, onProgress);
  });

  return {
    ask,
    failed,
    hasOlder,
    load,
    loading,
    loadOlder,
    messages,
    outgoing,
    pending,
    progress,
    request,
    stopWaiting,
  };
}

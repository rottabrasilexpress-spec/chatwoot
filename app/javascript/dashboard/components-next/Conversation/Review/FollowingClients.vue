<script setup>
import { watch, computed, ref } from 'vue';
import { useStore } from 'vuex';
import { useRouter } from 'vue-router';
import { useConversationFollowing } from 'dashboard/composables/useConversationFollowing';
import {
  followingMessagePreview,
  reviewWorkspacePath,
} from 'dashboard/helper/reviewWorkspace';
import ConversationApi from 'dashboard/api/inbox/conversation';
import Avatar from 'next/avatar/Avatar.vue';
import { useAlert } from 'dashboard/composables';
const store = useStore();
const copy = {
  title: 'Acompanhar clientes',
  refresh: 'Atualizar clientes',
  retry: 'Tentar novamente',
  description:
    'Lista compartilhada com a equipe. Não altera etiquetas ou a IA.',
  loading: 'Carregando clientes…',
  emptyTitle: 'Quem você quer acompanhar?',
  empty:
    'Abra uma conversa e clique em “Acompanhar cliente”. Ela aparecerá aqui para toda a equipe.',
  opening: 'Abrindo conversa…',
  ours: 'Rotta:',
  awaiting: 'Cliente aguardando resposta',
  more: 'Mostrar mais clientes',
  loadingMore: 'Carregando…',
};
const router = useRouter();
const { session, load, setFollowing } = useConversationFollowing({
  panel: true,
});
const opening = ref(null);
const accountId = computed(() => store.getters.getCurrentAccountId);
watch(session, () => load(), { immediate: true });
const open = async item => {
  if (opening.value) return;
  const state = session.value;
  const account = accountId.value;
  opening.value = item.id;
  try {
    const { data } = await ConversationApi.show(item.id);
    if (session.value !== state) return;
    await router.push(reviewWorkspacePath(data, account));
  } catch {
    useAlert(
      'Não foi possível abrir esta conversa. Atualize a lista e tente novamente.'
    );
  } finally {
    opening.value = null;
  }
};
const remove = async item => {
  if (await setFollowing(item.id, false))
    useAlert('Cliente retirado do acompanhamento da equipe.');
  else useAlert(session.value.error);
};
const isOurs = message => [1, 'outgoing'].includes(message?.message_type);
const time = message =>
  message?.created_at
    ? new Date(message.created_at * 1000).toLocaleString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      })
    : '';
</script>

<template>
  <section :aria-label="copy.title" class="min-w-0 max-w-4xl">
    <header
      class="flex flex-wrap items-start justify-between gap-x-6 gap-y-3 px-6 pt-6 pb-4"
    >
      <div class="min-w-0">
        <h2 class="m-0 text-lg font-semibold text-n-slate-12">
          {{ copy.title }}
        </h2>
        <p class="m-0 mt-1 text-sm text-n-slate-11">
          {{ copy.description }}
        </p>
      </div>
      <button
        type="button"
        class="inline-flex h-8 items-center gap-1.5 rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm font-medium text-n-slate-12 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-50"
        :disabled="session.loading"
        @click="load()"
      >
        <span
          class="i-lucide-refresh-cw size-3.5 text-n-slate-11"
          :class="{ 'animate-spin': session.loading }"
          aria-hidden="true"
        />{{ copy.refresh }}
      </button>
    </header>
    <div class="px-3 pb-6 sm:px-4">
      <p
        v-if="session.error"
        role="alert"
        class="mx-2 mb-3 text-sm text-n-ruby-11"
      >
        {{ session.error }}
        <button type="button" class="underline py-2" @click="load()">
          {{ copy.retry }}
        </button>
      </p>
      <p
        v-if="session.loading && !session.items.length"
        role="status"
        class="mx-2 text-sm text-n-slate-11"
      >
        {{ copy.loading }}
      </p>
      <div
        v-else-if="!session.items.length"
        class="mx-2 rounded-xl border border-dashed border-n-weak px-6 py-10 text-center text-n-slate-11"
      >
        <span
          class="i-lucide-eye mx-auto mb-3 block size-6 text-n-slate-10"
          aria-hidden="true"
        />
        <p class="m-0 font-medium text-n-slate-12">{{ copy.emptyTitle }}</p>
        <p class="m-0 mx-auto mt-2 max-w-sm text-sm">
          {{ copy.empty }}
        </p>
      </div>
      <ul class="m-0 list-none p-0">
        <li
          v-for="item in session.items"
          :key="item.id"
          class="group flex items-start gap-1 border-b border-n-weak last:border-b-0"
        >
          <button
            type="button"
            :disabled="Boolean(opening)"
            class="flex min-w-0 flex-1 gap-3 rounded-lg px-2 py-3.5 text-left hover:bg-n-alpha-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-60"
            @click="open(item)"
          >
            <Avatar
              :name="item.name"
              :src="item.avatar_url"
              :size="36"
              rounded-full
            />
            <span class="min-w-0 flex-1">
              <span class="flex items-baseline justify-between gap-3">
                <span
                  class="min-w-0 truncate text-sm text-n-slate-12"
                  :class="
                    isOurs(item.last_message) ? 'font-medium' : 'font-semibold'
                  "
                  >{{ item.name }}</span
                >
                <span class="flex shrink-0 items-center gap-1.5">
                  <span
                    v-if="!isOurs(item.last_message)"
                    class="size-2 rounded-full bg-n-brand"
                    :title="copy.awaiting"
                  /><span class="sr-only">{{
                    isOurs(item.last_message) ? '' : copy.awaiting
                  }}</span
                  ><time class="text-xs tabular-nums text-n-slate-11">{{
                    time(item.last_message)
                  }}</time>
                </span>
              </span>
              <span
                class="mt-1 block whitespace-pre-line break-words text-sm leading-relaxed line-clamp-2"
                :class="
                  isOurs(item.last_message)
                    ? 'text-n-slate-11'
                    : 'text-n-slate-12'
                "
                ><span
                  v-if="isOurs(item.last_message)"
                  class="me-1 text-n-slate-10"
                  >{{ copy.ours }}</span
                >{{ followingMessagePreview(item.last_message) }}</span
              >
              <span
                v-if="opening === item.id"
                class="mt-1 block text-xs text-n-brand"
                >{{ copy.opening }}</span
              >
            </span>
          </button>
          <button
            type="button"
            :aria-label="`Retirar ${item.name} do acompanhamento`"
            :title="`Retirar ${item.name} do acompanhamento`"
            :disabled="session.busy[item.id]"
            class="mt-3 grid size-8 shrink-0 place-items-center rounded-lg text-n-slate-10 hover:bg-n-alpha-2 hover:text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-50"
            @click="remove(item)"
          >
            <span class="i-lucide-x size-4" aria-hidden="true" />
          </button>
        </li>
      </ul>
      <button
        v-if="session.hasMore"
        type="button"
        :disabled="session.loading"
        class="mt-4 h-9 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm font-medium text-n-slate-12 hover:bg-n-alpha-2 disabled:opacity-50"
        @click="load(true)"
      >
        {{ session.loading ? copy.loadingMore : copy.more }}
      </button>
    </div>
  </section>
</template>

<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useEventListener, useWindowSize } from '@vueuse/core';
import SearchAPI from 'dashboard/api/search';
import { useKbd } from 'dashboard/composables/utils/useKbd';
import { localPhone } from 'dashboard/helper/rottaPhone';

// "Buscar cliente": results while typing (conversations and contacts), arrow
// keys and Enter to open one, Esc to close, Ctrl/⌘ K to focus it from
// anywhere. Enter without a pick opens the full search page.
const props = defineProps({
  accountId: { type: [Number, String], required: true },
});

const COPY = {
  placeholder: 'Buscar cliente',
  label: 'Buscar cliente por nome, telefone, e-mail ou mensagem',
  clear: 'Limpar busca',
  results: 'Resultados da busca',
  searching: q => `Buscando “${q}”…`,
  failed: 'Não foi possível buscar agora. Enter abre a busca completa.',
  empty: q =>
    `Nada encontrado para “${q}”. Confira o nome ou digite só os números do telefone.`,
  all: q => `Ver todos os resultados para “${q}”`,
  conversations: 'Conversas',
  contacts: 'Contatos',
};

const MIN_QUERY = 2;
const DEBOUNCE_MS = 220;
const PER_GROUP = 5;

const router = useRouter();
const shortcut = useKbd(['$mod', 'k']);
const { width: windowWidth, height: windowHeight } = useWindowSize();

const term = ref('');
const open = ref(false);
const loading = ref(false);
const failed = ref(false);
const conversations = ref([]);
const contacts = ref([]);
const active = ref(-1);
const formRef = ref(null);
const inputRef = ref(null);
const listRef = ref(null);
const position = ref({ top: 0, left: 0, width: 400 });

const query = computed(() => term.value.trim());
const searchable = computed(() => query.value.length >= MIN_QUERY);

const stripTilde = name => String(name || '').replace(/^[~\s]+/, '') || name;
const initial = name =>
  (stripTilde(name) || '?').replace(/[^\p{L}\p{N}]/gu, '').slice(0, 1) || '?';

const items = computed(() => [
  ...conversations.value.map(conversation => ({
    key: `conversation-${conversation.id}`,
    kind: 'conversation',
    id: conversation.id,
    title: stripTilde(conversation.contact?.name) || `#${conversation.id}`,
    detail:
      conversation.message?.content?.replace(/\s+/g, ' ').trim() ||
      localPhone(conversation.contact?.phone_number),
    meta: `#${conversation.id}`,
    thumbnail: conversation.contact?.thumbnail,
    initial: initial(conversation.contact?.name),
  })),
  ...contacts.value.map(contact => ({
    key: `contact-${contact.id}`,
    kind: 'contact',
    id: contact.id,
    title: stripTilde(contact.name) || localPhone(contact.phone_number),
    detail: localPhone(contact.phone_number) || contact.email || '',
    meta: '',
    thumbnail: contact.thumbnail,
    initial: initial(contact.name),
  })),
]);
const allIndex = computed(() => items.value.length);
const conversationItems = computed(() =>
  items.value.filter(item => item.kind === 'conversation')
);
const contactItems = computed(() =>
  items.value.filter(item => item.kind === 'contact')
);
const showPanel = computed(() => open.value && searchable.value);

const placePanel = () => {
  const rect = formRef.value?.getBoundingClientRect();
  if (!rect) return;
  const width = Math.min(
    440,
    Math.max(rect.width, 380),
    windowWidth.value - 16
  );
  const left = Math.min(rect.left, windowWidth.value - width - 8);
  position.value = { top: rect.bottom + 6, left: Math.max(8, left), width };
};

let timer;
let request = 0;
const runSearch = async () => {
  const q = query.value;
  request += 1;
  const revision = request;
  if (q.length < MIN_QUERY) {
    loading.value = false;
    conversations.value = [];
    contacts.value = [];
    return;
  }
  loading.value = true;
  failed.value = false;
  const [conversationResult, contactResult] = await Promise.allSettled([
    SearchAPI.conversations({ q }),
    SearchAPI.contacts({ q }),
  ]);
  if (revision !== request) return;
  conversations.value =
    conversationResult.status === 'fulfilled'
      ? (conversationResult.value.data?.payload?.conversations || []).slice(
          0,
          PER_GROUP
        )
      : [];
  contacts.value =
    contactResult.status === 'fulfilled'
      ? (contactResult.value.data?.payload?.contacts || []).slice(0, PER_GROUP)
      : [];
  failed.value =
    conversationResult.status === 'rejected' &&
    contactResult.status === 'rejected';
  loading.value = false;
  active.value = items.value.length ? 0 : -1;
};

watch(query, () => {
  clearTimeout(timer);
  active.value = -1;
  if (!searchable.value) {
    runSearch();
    return;
  }
  loading.value = true;
  timer = setTimeout(runSearch, DEBOUNCE_MS);
});

const openPanel = () => {
  placePanel();
  open.value = true;
};

const close = () => {
  open.value = false;
  active.value = -1;
};

const openFullSearch = () => {
  router.push({ name: 'search', query: query.value ? { q: query.value } : {} });
  close();
  inputRef.value?.blur();
};

const choose = item => {
  if (item.kind === 'conversation') {
    router.push({
      name: 'inbox_conversation',
      params: { accountId: props.accountId, conversation_id: item.id },
    });
  } else {
    router.push({
      name: 'contacts_edit',
      params: { accountId: props.accountId, contactId: item.id },
    });
  }
  close();
  inputRef.value?.blur();
};

const scrollActiveIntoView = async () => {
  await nextTick();
  listRef.value
    ?.querySelector('[data-active="true"]')
    ?.scrollIntoView({ block: 'nearest' });
};

// The last position (allIndex) is "Ver todos os resultados".
const move = step => {
  if (!showPanel.value) {
    openPanel();
    return;
  }
  const count = allIndex.value + 1;
  active.value = (active.value + step + count) % count;
  scrollActiveIntoView();
};

const onEnter = () => {
  if (!query.value) return;
  if (showPanel.value && active.value >= 0 && active.value < allIndex.value) {
    choose(items.value[active.value]);
    return;
  }
  openFullSearch();
};

const onEscape = () => {
  if (showPanel.value) {
    close();
    return;
  }
  term.value = '';
  inputRef.value?.blur();
};

const clear = () => {
  term.value = '';
  inputRef.value?.focus();
};

const focusSearch = () => {
  inputRef.value?.focus();
  inputRef.value?.select();
  openPanel();
};

// Capture phase: Ctrl/⌘ K reaches this before the command bar and the reply
// box, so the shortcut on the field does what it shows.
useEventListener(
  window,
  'keydown',
  event => {
    if (
      (event.ctrlKey || event.metaKey) &&
      !event.shiftKey &&
      !event.altKey &&
      event.key?.toLowerCase() === 'k' &&
      inputRef.value
    ) {
      event.preventDefault();
      event.stopImmediatePropagation();
      focusSearch();
    }
  },
  { capture: true }
);

useEventListener(
  document,
  'pointerdown',
  event => {
    if (!open.value) return;
    if (formRef.value?.contains(event.target)) return;
    if (listRef.value?.contains(event.target)) return;
    close();
  },
  { capture: true }
);

watch([windowWidth, windowHeight], () => {
  if (open.value) placePanel();
});

onBeforeUnmount(() => clearTimeout(timer));

const panelStyle = computed(() => ({
  top: `${position.value.top}px`,
  left: `${position.value.left}px`,
  width: `${position.value.width}px`,
  maxHeight: `${Math.max(240, windowHeight.value - position.value.top - 16)}px`,
}));
const indexOf = item => items.value.indexOf(item);
</script>

<template>
  <form
    ref="formRef"
    class="rotta-global-search"
    role="search"
    @submit.prevent="onEnter"
  >
    <span
      class="flex-shrink-0 i-lucide-search size-4 text-n-slate-10"
      aria-hidden="true"
    />
    <input
      ref="inputRef"
      v-model="term"
      type="search"
      autocomplete="off"
      spellcheck="false"
      class="rotta-global-search__input reset-base no-margin"
      :placeholder="COPY.placeholder"
      :aria-label="COPY.label"
      role="combobox"
      aria-autocomplete="list"
      aria-controls="rotta-global-search-results"
      :aria-expanded="showPanel"
      :aria-activedescendant="
        showPanel && active >= 0 ? `rotta-global-search-${active}` : undefined
      "
      @focus="openPanel"
      @input="openPanel"
      @keydown.down.prevent="move(1)"
      @keydown.up.prevent="move(-1)"
      @keydown.esc.prevent="onEscape"
    />
    <button
      v-if="term"
      type="button"
      class="rotta-global-search__clear"
      :aria-label="COPY.clear"
      @click="clear"
    >
      <span class="i-lucide-x size-3.5" aria-hidden="true" />
    </button>
    <kbd v-else class="rotta-global-search__kbd" aria-hidden="true">
      {{ shortcut }}
    </kbd>
  </form>

  <Teleport to="body">
    <Transition name="rotta-global-search-pop">
      <div
        v-if="showPanel"
        id="rotta-global-search-results"
        ref="listRef"
        class="rotta-global-search__panel"
        role="listbox"
        :aria-label="COPY.results"
        :style="panelStyle"
        @mousedown.prevent
      >
        <div
          v-if="loading && !items.length"
          class="rotta-global-search__state"
          role="status"
        >
          <span
            class="i-lucide-loader-circle size-4 animate-spin"
            aria-hidden="true"
          />
          {{ COPY.searching(query) }}
        </div>
        <div v-else-if="failed" class="rotta-global-search__state" role="alert">
          {{ COPY.failed }}
        </div>
        <div
          v-else-if="!items.length"
          class="rotta-global-search__state"
          role="status"
        >
          {{ COPY.empty(query) }}
        </div>
        <template v-else>
          <template
            v-for="group in [
              { title: COPY.conversations, list: conversationItems },
              { title: COPY.contacts, list: contactItems },
            ]"
            :key="group.title"
          >
            <div
              v-if="group.list.length"
              class="rotta-global-search__group"
              role="presentation"
            >
              {{ group.title }}
            </div>
            <button
              v-for="item in group.list"
              :id="`rotta-global-search-${indexOf(item)}`"
              :key="item.key"
              type="button"
              role="option"
              class="rotta-global-search__item"
              :data-active="active === indexOf(item)"
              :aria-selected="active === indexOf(item)"
              @mouseenter="active = indexOf(item)"
              @click="choose(item)"
            >
              <span class="rotta-global-search__avatar" aria-hidden="true">
                <img v-if="item.thumbnail" :src="item.thumbnail" alt="" />
                <template v-else>{{ item.initial }}</template>
              </span>
              <span class="rotta-global-search__text">
                <span class="rotta-global-search__title">{{ item.title }}</span>
                <span v-if="item.detail" class="rotta-global-search__detail">
                  {{ item.detail }}
                </span>
              </span>
              <span v-if="item.meta" class="rotta-global-search__meta">
                {{ item.meta }}
              </span>
              <span
                class="rotta-global-search__go i-lucide-corner-down-left size-3.5"
                aria-hidden="true"
              />
            </button>
          </template>
        </template>
        <button
          :id="`rotta-global-search-${allIndex}`"
          type="button"
          role="option"
          class="rotta-global-search__all"
          :data-active="active === allIndex"
          :aria-selected="active === allIndex"
          @mouseenter="active = allIndex"
          @click="openFullSearch"
        >
          <span class="i-lucide-search size-3.5" aria-hidden="true" />
          {{ COPY.all(query) }}
        </button>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.rotta-global-search {
  display: flex;
  flex: 1;
  align-items: center;
  gap: 0.5rem;
  min-width: 0;
  height: 2.25rem;
  padding: 0 0.375rem 0 0.75rem;
  border-radius: 12px;
  border: 1px solid rgb(var(--slate-5));
  @apply bg-n-solid-1;
  cursor: text;
  transition:
    border-color 120ms ease,
    box-shadow 120ms ease;
}

.rotta-global-search:hover {
  border-color: rgb(var(--slate-7));
}

.rotta-global-search:focus-within {
  border-color: rgb(var(--brand));
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rotta-global-search__input {
  flex: 1;
  width: 100%;
  min-width: 0;
  height: 100% !important;
  margin: 0 !important;
  padding: 0 !important;
  border: 0 !important;
  outline: none !important;
  text-overflow: ellipsis;
  box-shadow: none !important;
  background: transparent !important;
  font-size: 0.8125rem;
  @apply text-n-slate-12 placeholder:text-n-slate-10;
}

.rotta-global-search__input::-webkit-search-cancel-button {
  display: none;
}

.rotta-global-search__kbd {
  flex-shrink: 0;
  padding: 0.0625rem 0.375rem;
  border-radius: 6px;
  font-family: inherit;
  font-size: 0.625rem;
  line-height: 1rem;
  white-space: nowrap;
  border: 1px solid rgb(var(--slate-5));
  @apply text-n-slate-10 bg-n-slate-2;
}

.rotta-global-search:focus-within .rotta-global-search__kbd {
  visibility: hidden;
}

/* No celular não há teclado físico: o atalho só ocupava o campo */
@media (max-width: 767px) {
  .rotta-global-search__kbd {
    display: none;
  }
}

.rotta-global-search__clear {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.5rem;
  height: 1.5rem;
  border: 0;
  border-radius: 999px;
  @apply text-n-slate-11 bg-n-alpha-2;
  cursor: pointer;
}

.rotta-global-search__clear:hover {
  @apply bg-n-alpha-3 text-n-slate-12;
}

.rotta-global-search__panel {
  position: fixed;
  z-index: 9999;
  display: flex;
  flex-direction: column;
  overflow-y: auto;
  overscroll-behavior: contain;
  padding: 0.375rem;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 14px;
  box-shadow:
    0 12px 32px -8px rgb(15 23 42 / 0.22),
    0 2px 6px rgb(15 23 42 / 0.06);
}

.rotta-global-search__state {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.875rem 0.75rem;
  @apply text-n-slate-11;
  font-size: 0.8125rem;
  line-height: 1.4;
}

.rotta-global-search__group {
  padding: 0.5rem 0.625rem 0.25rem;
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  font-weight: 600;
}

.rotta-global-search__item,
.rotta-global-search__all {
  display: flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.625rem;
  width: 100%;
  min-height: 3rem;
  padding: 0.4375rem 0.625rem;
  border: 0;
  border-radius: 10px;
  background: transparent;
  text-align: start;
  cursor: pointer;
}

.rotta-global-search__item[data-active='true'],
.rotta-global-search__all[data-active='true'] {
  background: rgb(var(--brand) / 0.1);
}

.rotta-global-search__avatar {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2rem;
  height: 2rem;
  overflow: hidden;
  border-radius: 999px;
  @apply bg-n-alpha-2 text-n-slate-11;
  font-size: 0.8125rem;
  font-weight: 600;
}

.rotta-global-search__avatar img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.rotta-global-search__text {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.rotta-global-search__title,
.rotta-global-search__detail {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-global-search__title {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.25rem;
}

.rotta-global-search__detail {
  @apply text-n-slate-10;
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  line-height: 1.1rem;
}

.rotta-global-search__meta {
  flex-shrink: 0;
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  font-variant-numeric: tabular-nums;
}

.rotta-global-search__go {
  flex-shrink: 0;
  color: rgb(var(--brand));
  opacity: 0;
}

[data-active='true'] > .rotta-global-search__go {
  opacity: 1;
}

.rotta-global-search__all {
  min-height: 2.5rem;
  margin-top: 0.25rem;
  color: rgb(var(--brand));
  font-size: 0.8125rem;
  font-weight: 600;
}

.rotta-global-search-pop-enter-active,
.rotta-global-search-pop-leave-active {
  transition:
    opacity 120ms ease,
    transform 120ms ease;
}

.rotta-global-search-pop-enter-from,
.rotta-global-search-pop-leave-to {
  opacity: 0;
  transform: translateY(-4px) scale(0.985);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-global-search-pop-enter-active,
  .rotta-global-search-pop-leave-active {
    transition: none;
  }
}
</style>

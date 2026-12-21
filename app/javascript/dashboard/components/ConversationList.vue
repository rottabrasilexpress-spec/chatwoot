<script setup>
import { ref, computed, provide, watch } from 'vue';
import { Virtualizer } from 'virtua/vue';
import { useBreakpoints } from '@vueuse/core';
import { useChatListKeyboardEvents } from 'dashboard/composables/chatlist/useChatListKeyboardEvents';
import ConversationItem from './ConversationItem.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import IntersectionObserver from 'dashboard/components/IntersectionObserver.vue';

import wootConstants from 'dashboard/constants/globals';

const props = defineProps({
  conversationList: { type: Array, default: () => [] },
  searchMode: { type: Boolean, default: false },
  isLoading: { type: Boolean, default: false },
  showEndOfListMessage: { type: Boolean, default: false },
  label: { type: String, default: '' },
  teamId: { type: [String, Number], default: 0 },
  foldersId: { type: [String, Number], default: 0 },
  conversationType: { type: String, default: '' },
  showAssignee: { type: Boolean, default: false },
  isOnExpandedLayout: { type: Boolean, default: false },
});

const emit = defineEmits(['loadMore']);

const conversationListRef = ref(null);
const virtualListRef = ref(null);
const isContextMenuOpen = ref(false);
const hasUserScrolled = ref(false);

provide('contextMenuElementTarget', virtualListRef);

const breakpoints = useBreakpoints({
  lg: wootConstants.LARGE_SCREEN_BREAKPOINT,
});
const isLgScreen = breakpoints.greaterOrEqual('lg');
const showExpandedCards = computed(
  () => props.isOnExpandedLayout && isLgScreen.value
);

useChatListKeyboardEvents(conversationListRef);

const intersectionObserverOptions = computed(() => ({
  root: conversationListRef.value,
  rootMargin: '100px 0px 100px 0px',
}));

const onContextMenuToggle = state => {
  isContextMenuOpen.value = state;
};

const loadMoreConversations = () => {
  emit('loadMore');
};

const onConversationListScroll = event => {
  // Do not let the initial layout or a programmatic scroll walk through every
  // page. Pagination should start only after the agent intentionally scrolls.
  if (event?.isTrusted === false) return;
  hasUserScrolled.value = true;
};

watch(
  () => [props.label, props.teamId, props.foldersId, props.conversationType],
  () => {
    // A new inbox/filter must wait for a fresh intentional scroll before
    // asking for another page. Reusing the previous gate can paginate a new
    // result set automatically as soon as its sentinel mounts.
    hasUserScrolled.value = false;
  }
);

provide('toggleContextMenu', onContextMenuToggle);

defineExpose({ conversationListRef });
</script>

<template>
  <div
    ref="conversationListRef"
    class="flex-1 min-h-0 overflow-y-auto conversations-list bg-n-slate-2"
    :class="{ '!overflow-hidden': isContextMenuOpen }"
    @scroll.passive="onConversationListScroll"
  >
    <Virtualizer
      ref="virtualListRef"
      v-slot="{ item }"
      :data="conversationList"
      class="pt-1 [&>div]:px-2 [&>div]:py-[3px]"
    >
      <ConversationItem
        :source="item"
        :search-mode="searchMode"
        :label="label"
        :team-id="teamId"
        :folders-id="foldersId"
        :conversation-type="conversationType"
        :show-assignee="showAssignee"
        :show-expanded="showExpandedCards"
      />
    </Virtualizer>
    <div v-if="isLoading" class="flex justify-center my-4">
      <Spinner class="text-n-brand" />
    </div>
    <p v-else-if="showEndOfListMessage" class="p-4 text-center text-n-slate-11">
      {{ $t('CHAT_LIST.EOF') }}
    </p>
    <IntersectionObserver
      v-else-if="hasUserScrolled"
      :options="intersectionObserverOptions"
      @observed="loadMoreConversations"
    />
  </div>
</template>

<style scoped>
/* Phone: the round menu button floats over the bottom-left corner; the end of
   the list scrolls clear of it. */
@media (max-width: 767px) {
  .conversations-list {
    padding-bottom: 5rem;
  }
}
</style>

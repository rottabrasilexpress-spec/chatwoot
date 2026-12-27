<script setup>
import { computed } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import HubSeal from './HubSeal.vue';
import HubRegisterButton from './HubRegisterButton.vue';
import {
  docName,
  docStateText,
  freightCollection,
  freightDetail,
  roleName,
  signerTone,
} from './hubText';
import {
  hubDayLabel,
  hubSegmentDone,
  hubSteps,
  hubTimeLabel,
  hubTone,
  wasUsed,
} from 'dashboard/helper/rottaHubTrail';
import { useRottaHubTrail } from 'dashboard/composables/useRottaHubTrail';
import { CLOSED_PICKUP_LABEL } from 'dashboard/helper/rottaPickup';
import { openMoveDialog } from 'dashboard/helper/moveDialog';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';

// Contact side panel: the same route drawn vertically, with each document's
// state, its signers and the hub action behind every stop.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  conversationId: { type: [Number, String], default: null },
});

const { t } = useI18n();
const store = useStore();
const closed = computed(
  () =>
    store.getters
      .getConversationById?.(props.conversationId)
      ?.labels?.includes(CLOSED_PICKUP_LABEL) === true
);
const { trail, freights, freight, selectFreight, isSyncing } = useRottaHubTrail(
  () => props.contact,
  { sync: true }
);

const TONE_TEXT = {
  signed: 'text-n-teal-11',
  partial: 'text-n-teal-11',
  waiting: 'text-n-amber-11',
  alert: 'text-n-ruby-11',
  idle: 'text-n-slate-11',
};

const SIGNER_DOT = {
  signed: 'bg-n-teal-9',
  waiting: 'bg-n-amber-9',
  alert: 'bg-n-ruby-9',
  idle: 'bg-n-slate-8',
};

const steps = computed(() => hubSteps(freight.value));
const linked = computed(() => Boolean(trail.value?.linked && freight.value));
const syncedAt = computed(() => hubTimeLabel(trail.value?.syncedAt));

const stepWhen = doc => {
  if (doc.state === 'signed') return hubDayLabel(doc.done_at);
  return hubDayLabel(doc.sent_at);
};

const openDoc = docKey =>
  openHubDoc({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: freight.value?.id,
    docKey,
    closed: closed.value,
  });
const askMove = () =>
  openMoveDialog({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: freight.value.id,
  });
const openFreight = () => {
  const pending = steps.value.find(step => step.doc.state !== 'signed');
  openDoc((pending || steps.value[0]).key);
};
</script>

<template>
  <section
    v-if="trail || isSyncing"
    class="mx-4 mb-4 overflow-hidden rounded-[0.875rem] border border-n-weak bg-n-solid-1 shadow-sm"
    aria-labelledby="rotta-hub-panel-title"
  >
    <header class="flex items-start justify-between gap-3 px-4 pb-3 pt-3.5">
      <div class="min-w-0">
        <h3
          id="rotta-hub-panel-title"
          class="m-0 text-sm font-semibold leading-5 text-n-slate-12"
        >
          {{ t('ROTTA_HUB.TRAIL_LABEL') }}
        </h3>
        <p
          v-if="linked"
          class="m-0 mt-0.5 truncate text-xs tabular-nums text-n-slate-11"
        >
          {{ freightCollection(t, freight) }}, {{ freightDetail(t, freight) }}
        </p>
        <p v-else-if="trail" class="m-0 mt-0.5 text-xs text-n-slate-11">
          {{ t('ROTTA_HUB.PANEL.NOT_LINKED') }}
        </p>
        <p
          v-else
          class="m-0 mt-0.5 flex items-center gap-1.5 text-xs text-n-slate-11"
        >
          <span
            class="i-lucide-loader-circle size-3.5 motion-safe:animate-spin"
            aria-hidden="true"
          />
          {{ t('ROTTA_HUB.PANEL.LOADING') }}
        </p>
      </div>
      <button
        v-if="linked"
        type="button"
        class="inline-flex h-8 shrink-0 items-center gap-1.5 rounded-full bg-n-brand/10 px-3 text-xs font-semibold text-n-brand transition-colors hover:bg-n-brand/20 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        @click="openFreight"
      >
        {{ t('ROTTA_HUB.PANEL.OPEN_FREIGHT') }}
        <span class="i-lucide-external-link size-3.5" aria-hidden="true" />
      </button>
    </header>

    <template v-if="linked">
      <div
        v-if="freights.length > 1"
        class="flex gap-1.5 overflow-x-auto px-4 pb-3"
        role="tablist"
        :aria-label="t('ROTTA_HUB.FREIGHTS.PICK')"
      >
        <button
          v-for="item in freights"
          :key="item.id"
          type="button"
          role="tab"
          :aria-selected="item.id === freight.id"
          class="shrink-0 rounded-full px-2.5 py-1 text-xs font-medium tabular-nums ring-1 ring-inset transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          :class="
            item.id === freight.id
              ? 'bg-n-alpha-2 text-n-slate-12 ring-n-strong'
              : 'text-n-slate-11 ring-n-weak hover:text-n-slate-12'
          "
          @click="selectFreight(item.id)"
        >
          {{ freightCollection(t, item) }}
        </button>
      </div>

      <ol class="m-0 list-none px-2 pb-2">
        <li v-for="(step, index) in steps" :key="step.key" class="relative">
          <span
            v-if="index < steps.length - 1"
            aria-hidden="true"
            class="absolute -bottom-1.5 start-[17px] top-[34px]"
            :class="
              hubSegmentDone(steps, index + 1)
                ? 'w-0.5 rounded-full bg-n-teal-9'
                : 'w-0 border-s-2 border-dotted border-n-slate-8'
            "
          />
          <button
            type="button"
            class="group flex w-full items-start gap-3 rounded-lg px-2 py-2.5 text-start transition-colors hover:bg-n-alpha-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
            @click="openDoc(step.key)"
          >
            <HubSeal :state="step.doc.state" size="md" />
            <span class="min-w-0 flex-1">
              <span class="flex items-baseline justify-between gap-2">
                <span class="text-sm font-medium leading-5 text-n-slate-12">
                  {{ docName(t, step.key, true) }}
                </span>
                <span class="shrink-0 text-xs tabular-nums text-n-slate-10">
                  {{ stepWhen(step.doc) }}
                </span>
              </span>
              <span
                class="block text-xs leading-4"
                :class="TONE_TEXT[hubTone(step.doc.state)]"
              >
                {{ docStateText(t, step.doc) }}
              </span>
              <span
                v-if="
                  step.doc.state !== 'missing' && step.doc.signers?.length > 1
                "
                class="mt-1.5 flex flex-wrap gap-1.5"
              >
                <span
                  v-for="signer in step.doc.signers"
                  :key="signer.role"
                  class="inline-flex items-center gap-1 rounded-md bg-n-alpha-1 px-1.5 py-0.5 text-xs text-n-slate-11"
                >
                  <span
                    class="size-1.5 rounded-full"
                    :class="SIGNER_DOT[signerTone(signer.status, step.doc)]"
                    aria-hidden="true"
                  />
                  {{ roleName(t, signer.role) }}
                </span>
              </span>
            </span>
            <span
              class="i-lucide-chevron-right mt-0.5 size-4 shrink-0 text-n-slate-9 transition-colors group-hover:text-n-slate-11"
              aria-hidden="true"
            />
          </button>
        </li>
      </ol>

      <div v-if="wasUsed(freight)" class="px-4 pb-3">
        <button
          type="button"
          class="flex h-9 w-full items-center justify-center gap-2 rounded-full bg-n-alpha-2 text-xs font-semibold text-n-slate-12 transition-colors hover:bg-n-alpha-3 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          @click="askMove"
        >
          <span class="i-lucide-truck size-4" aria-hidden="true" />
          {{ t('ROTTA_HUB.PANEL.NEW_MOVE') }}
        </button>
      </div>

      <footer
        v-if="syncedAt"
        class="border-t border-n-weak px-4 py-2.5 text-xs tabular-nums text-n-slate-10"
      >
        {{ t('ROTTA_HUB.PANEL.SYNCED', { time: syncedAt }) }}
      </footer>
    </template>

    <div v-else-if="trail && conversationId" class="px-4 pb-4">
      <HubRegisterButton :conversation-id="conversationId" />
    </div>
  </section>
</template>

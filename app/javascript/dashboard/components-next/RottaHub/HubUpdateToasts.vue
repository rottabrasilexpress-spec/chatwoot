<script setup>
import { useRouter } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import HubSeal from './HubSeal.vue';
import { frontendURL } from 'dashboard/helper/URLHelper';
import {
  hubDocUrl,
  hubTone,
  openHub as openHubWindow,
} from 'dashboard/helper/rottaHubTrail';
import {
  dismissAllHubUpdates,
  dismissHubUpdate,
  hubUpdates,
} from 'dashboard/composables/useRottaHubUpdates';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { NOTICE_DOCS } from 'dashboard/helper/hubClientNotice';
import { openPayments } from 'dashboard/helper/rottaPayments';

const router = useRouter();

const BORDERS = {
  signed: 'border-n-teal-7',
  partial: 'border-n-blue-7',
  waiting: 'border-n-amber-7',
  alert: 'border-n-ruby-7',
  idle: 'border-n-slate-7',
};

// A cancellation is idle on the trail, but here it must stand out.
const borderFor = update =>
  update.state === 'canceled'
    ? BORDERS.alert
    : BORDERS[hubTone(update.state)] || BORDERS.idle;

const openChat = update => {
  dismissHubUpdate(update.key);
  return router.push(
    frontendURL(
      `accounts/${update.accountId}/conversations/${update.conversationId}`
    )
  );
};

const paymentMeta = update =>
  update.events.find(event => event.meta?.doc === 'payment')?.meta;
const openFinance = update => {
  dismissHubUpdate(update.key);
  openPayments({
    contactId: update.contactId,
    conversationId: update.conversationId,
    freightId: paymentMeta(update).freight_id,
  });
};

// A contract or inventory that just went out: the message for the client is
// ready in the document window.
const sentMeta = update =>
  update.events.find(
    ({ meta }) => meta?.kind === 'sent' && NOTICE_DOCS.includes(meta.doc)
  )?.meta;
const notifyClient = async update => {
  const meta = sentMeta(update);
  await openChat(update);
  openHubDoc({
    contactId: update.contactId,
    conversationId: update.conversationId,
    freightId: meta.freight_id,
    docKey: meta.doc,
  });
};

const openHub = update => {
  const meta = update.events[0]?.meta || {};
  dismissHubUpdate(update.key);
  openHubWindow(hubDocUrl(update.hubUrl, meta.freight_id, meta.doc));
};
</script>

<template>
  <Teleport to="body">
    <section
      v-if="hubUpdates.length || $slots.default"
      :aria-label="$t('ROTTA_HUB.UPDATES.LABEL')"
      class="rotta-corner-notices pointer-events-none fixed top-16 right-4 z-[72] flex max-h-[calc(100dvh-5rem)] w-[min(24rem,calc(100vw-2rem))] flex-col gap-2 [&>*]:pointer-events-auto"
    >
      <button
        v-if="hubUpdates.length > 1"
        type="button"
        class="self-end rounded-lg bg-n-surface-1/90 px-2 py-1 text-xs text-n-slate-11 shadow hover:text-n-slate-12"
        @click="dismissAllHubUpdates"
      >
        {{ $t('ROTTA_HUB.UPDATES.CLOSE_ALL') }}
      </button>
      <TransitionGroup
        tag="ul"
        class="m-0 flex list-none flex-col gap-2 p-0"
        enter-from-class="translate-x-6 opacity-0"
        enter-active-class="transition duration-300 ease-out motion-reduce:transition-none"
        leave-active-class="transition duration-150 ease-in motion-reduce:transition-none"
        leave-to-class="opacity-0"
      >
        <li
          v-for="update in hubUpdates"
          :key="update.key"
          role="status"
          aria-live="polite"
          class="rotta-hub-toast rounded-xl border-l-4 p-3 text-n-slate-12 shadow-xl ring-1 ring-n-weak"
          :class="borderFor(update)"
        >
          <div class="flex items-start gap-3">
            <HubSeal :state="update.state" size="md" />
            <div class="min-w-0 flex-1">
              <p class="truncate text-sm font-semibold">
                {{ update.contactName }}
              </p>
              <p
                v-for="(event, index) in update.events"
                :key="index"
                class="text-sm text-n-slate-11"
              >
                {{ event.text }}
              </p>
              <div class="mt-2 flex flex-wrap gap-2">
                <button
                  v-if="update.conversationId && sentMeta(update)"
                  type="button"
                  class="rounded-lg bg-n-brand px-2.5 py-1 text-xs font-medium text-white hover:opacity-90"
                  @click="notifyClient(update)"
                >
                  {{ $t('ROTTA_HUB.UPDATES.NOTIFY') }}
                </button>
                <button
                  v-if="update.conversationId"
                  type="button"
                  class="rounded-lg px-2.5 py-1 text-xs font-medium"
                  :class="
                    sentMeta(update)
                      ? 'text-n-slate-12 ring-1 ring-n-weak hover:bg-n-alpha-2'
                      : 'bg-n-brand text-white hover:opacity-90'
                  "
                  @click="openChat(update)"
                >
                  {{ $t('ROTTA_HUB.UPDATES.OPEN_CHAT') }}
                </button>
                <button
                  v-if="paymentMeta(update)"
                  type="button"
                  class="rounded-lg px-2.5 py-1 text-xs font-medium text-n-slate-12 ring-1 ring-n-weak hover:bg-n-alpha-2"
                  @click="openFinance(update)"
                >
                  {{ $t('ROTTA_HUB.UPDATES.OPEN_PAYMENTS') }}
                </button>
                <button
                  v-if="update.hubUrl"
                  type="button"
                  class="rounded-lg px-2.5 py-1 text-xs font-medium text-n-slate-12 ring-1 ring-n-weak hover:bg-n-alpha-2"
                  @click="openHub(update)"
                >
                  {{ $t('ROTTA_HUB.UPDATES.OPEN_HUB') }}
                </button>
              </div>
            </div>
            <button
              type="button"
              class="grid size-7 shrink-0 place-items-center rounded-lg text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
              :aria-label="$t('ROTTA_HUB.UPDATES.CLOSE')"
              @click="dismissHubUpdate(update.key)"
            >
              <Icon icon="i-lucide-x" class="size-4" />
            </button>
          </div>
        </li>
      </TransitionGroup>
      <!-- The other notices of the corner, always below these. -->
      <slot />
    </section>
  </Teleport>
</template>

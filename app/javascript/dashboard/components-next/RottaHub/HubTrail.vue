<script setup>
import { useI18n } from 'vue-i18n';
import HubRoute from './HubRoute.vue';
import HubFreightSwitch from './HubFreightSwitch.vue';
import HubRegisterButton from './HubRegisterButton.vue';
import PaymentMark from 'dashboard/components-next/RottaPayments/PaymentMark.vue';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { openPayments } from 'dashboard/helper/rottaPayments';
import { useRottaHubTrail } from 'dashboard/composables/useRottaHubTrail';

const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  conversationId: { type: [Number, String], default: null },
  compact: { type: Boolean, default: false },
  showRegister: { type: Boolean, default: false },
  closed: { type: Boolean, default: false },
  sync: { type: Boolean, default: false },
  schedule: { type: Object, default: null },
});

// Horizontal trail for the conversation header and the move cards. Each stop
// asks before opening that document in the hub.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const { trail, freights, freight, selectFreight } = useRottaHubTrail(
  () => props.contact,
  { sync: props.sync }
);

const openDoc = docKey =>
  openHubDoc({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: freight.value?.id,
    docKey,
    closed: props.closed,
  });
const openFinance = () =>
  openPayments({
    contactId: props.contact.id,
    conversationId: props.conversationId,
    freightId: freight.value.id,
  });
</script>

<template>
  <div
    v-if="trail?.linked && freight"
    v-bind="$attrs"
    class="flex min-w-0 flex-wrap items-center gap-1.5"
  >
    <div
      role="group"
      :aria-label="t('ROTTA_HUB.TRAIL_LABEL')"
      class="flex shrink-0 items-center rounded-full bg-n-alpha-1 p-0.5 ring-1 ring-inset ring-n-weak"
    >
      <HubRoute
        :freight="freight"
        size="md"
        :labels="!compact"
        interactive
        @select="openDoc"
      />
    </div>
    <PaymentMark
      v-if="closed && conversationId"
      :contact="contact"
      :freight="freight"
      :schedule="schedule"
      interactive
      @open="openFinance"
    />
    <HubFreightSwitch
      v-if="freights.length > 1"
      :freights="freights"
      :selected-id="freight.id"
      @select="selectFreight"
    />
  </div>
  <div
    v-else-if="showRegister && conversationId && trail && !trail.linked"
    v-bind="$attrs"
    class="flex"
  >
    <HubRegisterButton :conversation-id="conversationId" />
  </div>
</template>

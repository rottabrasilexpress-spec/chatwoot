<script setup>
import HubRoute from './HubRoute.vue';
import PaymentMark from 'dashboard/components-next/RottaPayments/PaymentMark.vue';
import { useRottaHubTrail } from 'dashboard/composables/useRottaHubTrail';

// Three seals beside the name in the conversation list: the route at a glance.
// Closed clients also show where their payments stand.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  closed: { type: Boolean, default: false },
  schedule: { type: Object, default: null },
});

const { trail, freight } = useRottaHubTrail(() => props.contact);
</script>

<template>
  <span
    v-if="trail?.linked && freight"
    class="inline-flex shrink-0 items-center gap-1.5"
  >
    <HubRoute :freight="freight" size="xs" :labels="false" />
    <PaymentMark
      v-if="closed"
      :contact="contact"
      :freight="freight"
      :schedule="schedule"
      size="xs"
    />
  </span>
</template>

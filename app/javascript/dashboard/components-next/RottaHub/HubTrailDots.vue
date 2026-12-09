<script setup>
import HubRoute from './HubRoute.vue';
import { useRottaHubTrail } from 'dashboard/composables/useRottaHubTrail';

// Three seals beside the name in the conversation list: the route at a glance.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const { trail, freight } = useRottaHubTrail(() => props.contact);
</script>

<template>
  <HubRoute
    v-if="trail?.linked && freight"
    :freight="freight"
    size="xs"
    :labels="false"
    class="shrink-0"
  />
</template>

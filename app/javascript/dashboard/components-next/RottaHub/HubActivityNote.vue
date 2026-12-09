<script setup>
import { computed, ref } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import HubSeal from './HubSeal.vue';
import HubDocDialog from './HubDocDialog.vue';
import { HUB_DOC_KEYS } from 'dashboard/helper/rottaHubTrail';

// Activity line written by RottaHub::Notes when a document changes in the
// hub. It never reaches the client: activity messages are not sent out.
const props = defineProps({
  content: { type: String, default: '' },
  note: { type: Object, required: true },
});

const store = useStore();
const { t } = useI18n();
const dialogRef = ref(null);

const contact = computed(() => {
  const senderId = store.getters.getSelectedChat?.meta?.sender?.id;
  return senderId ? store.getters['contacts/getContact'](senderId) : {};
});

const text = computed(() =>
  props.content.replace(/^Hub Rotta\s*·\s*/, '').trim()
);
const docKey = computed(() =>
  HUB_DOC_KEYS.includes(props.note.doc) ? props.note.doc : ''
);
const freightId = computed(
  () => props.note.freightId || props.note.freight_id || ''
);

const openDoc = () => dialogRef.value?.open(freightId.value, docKey.value);
</script>

<template>
  <span class="flex min-w-0 items-center gap-2">
    <HubSeal :state="note.state" size="sm" />
    <span class="min-w-0" :title="text">{{ text }}</span>
    <button
      v-if="docKey && freightId"
      type="button"
      class="shrink-0 rounded font-medium text-n-blue-11 hover:underline focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      @click="openDoc"
    >
      {{ t('ROTTA_HUB.NOTE.OPEN') }}
    </button>
    <HubDocDialog
      v-if="docKey && freightId"
      ref="dialogRef"
      :contact="contact"
    />
  </span>
</template>

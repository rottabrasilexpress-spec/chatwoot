<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import { moveStops } from 'dashboard/helper/rottaRoute';
import { hubDateGap, pickupDateLabel } from 'dashboard/helper/rottaPickup';
import { useRottaHubTrail } from 'dashboard/composables/useRottaHubTrail';

// Conversation header of a closed move: where it is picked up (green), where
// it is delivered (red), both dates and the pencil that changes them.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  contact: { type: Object, default: () => ({}) },
  schedule: { type: Object, default: null },
  name: { type: String, default: '' },
  suffix: { type: String, default: '' },
  // Date under the city, for the narrow header and phones.
  stacked: { type: Boolean, default: false },
});

const emit = defineEmits(['editDates']);

const { t } = useI18n();
const store = useStore();
const readingId = ref(null);

const stops = computed(() =>
  moveStops({
    contact: props.contact,
    schedule: props.schedule,
    name: props.name,
    suffix: props.suffix,
  }).map(stop => {
    const isPickup = stop.key === 'pickup';
    const label = isPickup
      ? t('ROTTA_PICKUP.COLLECTION_SHORT')
      : t('ROTTA_PICKUP.DELIVERY_SHORT');
    const dateText = stop.shortDate || t('ROTTA_PICKUP.PENDING');
    return {
      ...stop,
      label,
      dateText,
      title: [label, stop.place, stop.date || t('ROTTA_PICKUP.PENDING')]
        .filter(Boolean)
        .join(', '),
      dot: isPickup ? 'bg-n-teal-9' : 'bg-n-ruby-9',
      tone: isPickup ? 'text-n-teal-11' : 'text-n-ruby-11',
    };
  })
);
// The chat and the contract with different days: the team has to know which
// one is right before the truck is booked.
const { freights } = useRottaHubTrail(() => props.contact);
const dateGap = computed(() => {
  const gap = hubDateGap(props.schedule, freights.value);
  if (!gap) return null;
  const parts = [
    gap.pickup &&
      t('ROTTA_PICKUP.HUB_GAP_PICKUP', { date: pickupDateLabel(gap.pickup) }),
    gap.delivery &&
      t('ROTTA_PICKUP.HUB_GAP_DELIVERY', {
        date: pickupDateLabel(gap.delivery),
      }),
  ].filter(Boolean);
  return {
    day: pickupDateLabel(gap.pickup || gap.delivery).slice(0, 5),
    title: t('ROTTA_PICKUP.HUB_GAP_TITLE', { dates: parts.join(', ') }),
  };
});
const isIncomplete = computed(() => stops.value.some(stop => !stop.place));
const isReading = computed(() => readingId.value === props.conversationId);

const fillRoute = async () => {
  if (readingId.value) return;
  const { contact, conversationId } = props;
  readingId.value = conversationId;
  try {
    const { data } = await ConversationAiAPI.profile(conversationId, {
      routeOnly: true,
    });
    const { origin, destination } = data.profile || {};
    const latest = store.getters['contacts/getContact'](contact.id);
    await store.dispatch('contacts/updateContact', {
      ...contact,
      ...latest,
      custom_attributes: {
        ...(latest?.custom_attributes || contact.custom_attributes),
        rotta_move_profile: data.profile,
      },
    });
    useAlert(
      origin && destination
        ? t('ROTTA_PICKUP.ROUTE_SAVED')
        : t('ROTTA_PICKUP.ROUTE_INCOMPLETE')
    );
  } catch (error) {
    useAlert(error.response?.data?.error || t('ROTTA_PICKUP.ROUTE_ERROR'));
  } finally {
    readingId.value = null;
  }
};
</script>

<template>
  <div
    class="inline-flex min-w-0 max-w-full items-center bg-n-alpha-1 ring-1 ring-inset ring-n-weak ps-3 pe-1"
    :class="stacked ? 'rounded-2xl' : 'rounded-full'"
    data-testid="move-route-bar"
  >
    <dl class="m-0 flex min-w-0 items-center gap-2 py-1 text-xs leading-4">
      <template v-for="(stop, index) in stops" :key="stop.key">
        <span
          v-if="index"
          class="i-lucide-arrow-right size-3 shrink-0 text-n-slate-9 rtl:rotate-180"
          aria-hidden="true"
        />
        <div class="flex min-w-0 items-center gap-1.5" :title="stop.title">
          <span
            class="size-2 shrink-0 rounded-full"
            :class="stop.dot"
            aria-hidden="true"
          />
          <div
            class="flex min-w-0"
            :class="stacked ? 'flex-col' : 'items-baseline gap-1.5'"
          >
            <dt
              class="min-w-0 font-semibold"
              :class="[stop.tone, stacked ? 'break-words' : 'truncate']"
            >
              <span v-if="stop.place" class="sr-only">{{ stop.label }}</span>
              {{ stop.place || stop.label }}
            </dt>
            <dd
              class="m-0 shrink-0 whitespace-nowrap tabular-nums"
              :class="stop.date ? 'text-n-slate-12' : 'text-n-slate-10'"
            >
              {{ stop.dateText }}
            </dd>
          </div>
        </div>
      </template>
    </dl>
    <button
      v-if="isIncomplete"
      type="button"
      :disabled="Boolean(readingId)"
      :aria-label="
        isReading
          ? t('ROTTA_PICKUP.READING_ROUTE')
          : t('ROTTA_PICKUP.FILL_ROUTE')
      "
      :title="
        isReading
          ? t('ROTTA_PICKUP.READING_ROUTE')
          : t('ROTTA_PICKUP.FILL_ROUTE')
      "
      class="flex size-7 shrink-0 items-center justify-center rounded-full text-n-slate-11 transition-colors duration-150 hover:bg-n-alpha-2 hover:text-n-brand focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand ms-1"
      @click="fillRoute"
    >
      <span
        class="size-3.5"
        :class="
          isReading
            ? 'i-lucide-loader-circle animate-spin'
            : 'i-lucide-sparkles'
        "
        aria-hidden="true"
      />
    </button>
    <button
      v-if="dateGap"
      type="button"
      data-testid="hub-date-gap"
      :aria-label="dateGap.title"
      :title="dateGap.title"
      class="ms-1.5 flex shrink-0 items-center whitespace-nowrap bg-n-amber-3 px-2 text-xs font-semibold tabular-nums text-n-amber-11 transition-colors duration-150 hover:bg-n-amber-4 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :class="
        stacked
          ? 'my-1 me-1 flex-col rounded-xl py-0.5 leading-4'
          : 'h-6 gap-1 rounded-full'
      "
      @click="emit('editDates')"
    >
      <span
        v-if="!stacked"
        class="i-lucide-triangle-alert size-3"
        aria-hidden="true"
      />
      <span>{{ t('ROTTA_PICKUP.HUB_GAP') }}</span>
      <span>{{ dateGap.day }}</span>
    </button>
    <!-- On a narrow screen the warning takes its place: both edit the dates. -->
    <button
      v-if="!stacked || !dateGap"
      type="button"
      :aria-label="t('ROTTA_PICKUP.EDIT_DATES')"
      :title="t('ROTTA_PICKUP.EDIT_DATES')"
      class="flex size-7 shrink-0 items-center justify-center rounded-full text-n-slate-11 transition-colors duration-150 hover:bg-n-alpha-2 hover:text-n-brand focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :class="{ 'ms-1': !isIncomplete }"
      @click="emit('editDates')"
    >
      <span class="i-lucide-pencil size-3.5" aria-hidden="true" />
    </button>
  </div>
</template>

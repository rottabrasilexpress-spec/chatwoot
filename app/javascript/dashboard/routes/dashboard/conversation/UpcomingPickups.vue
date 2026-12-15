<script setup>
import { useI18n } from 'vue-i18n';
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PickupSortButton from 'dashboard/components-next/Conversation/Pickups/PickupSortButton.vue';
import { usePickupSort } from 'dashboard/composables/usePickupSort';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import {
  pickupRevision,
  editPickupDates,
  announcePickupChange,
} from 'dashboard/composables/useRottaPickupDialog';
import api from 'dashboard/api/rottaPickups';
import HubTrail from 'dashboard/components-next/RottaHub/HubTrail.vue';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import {
  isFlexiblePickup,
  pickupDateLabel,
  splitPickupName,
} from 'dashboard/helper/rottaPickup';

const { t } = useI18n();

const store = useStore();
// The card carries the trail as loaded; the contact in the store is the live
// copy, updated by the hub in real time.
const hubContact = item => {
  const live = store.getters['contacts/getContact'](item.contact_id);
  if (live?.custom_attributes?.rotta_hub) return live;
  return { id: item.contact_id, custom_attributes: { rotta_hub: item.hub } };
};
const route = useRoute();
const items = ref([]);
const page = ref(1);
const pickupSort = usePickupSort();
const total = ref(0);
const hasMore = ref(false);
const loading = ref(true);
const error = ref(false);
const completing = ref(null);
const fillingRoute = ref(null);
const routeFields = computed(() => [
  { key: 'origin', title: t('ROTTA_PICKUP.ORIGIN') },
  { key: 'destination', title: t('ROTTA_PICKUP.DESTINATION') },
]);
const layoutOptions = [
  {
    id: 'list',
    title: () => t('ROTTA_PICKUP.LAYOUT_LIST'),
    icon: 'i-lucide-list',
    columns: 'grid-cols-1',
  },
  {
    id: 'large',
    title: () => t('ROTTA_PICKUP.LAYOUT_LARGE'),
    icon: 'i-lucide-panels-top-left',
    columns: 'grid-cols-1 xl:grid-cols-2',
  },
  {
    id: 'cards',
    title: () => t('ROTTA_PICKUP.LAYOUT_CARDS'),
    icon: 'i-lucide-layout-grid',
    columns: 'grid-cols-1 md:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4',
  },
  {
    id: 'compact',
    title: () => t('ROTTA_PICKUP.LAYOUT_COMPACT'),
    icon: 'i-lucide-grid-3x3',
    columns: 'grid-cols-[repeat(auto-fill,minmax(min(100%,19rem),1fr))]',
  },
  {
    id: 'mini',
    title: () => t('ROTTA_PICKUP.LAYOUT_MINI'),
    icon: 'i-lucide-grip',
    columns: 'grid-cols-[repeat(auto-fill,minmax(min(100%,14rem),1fr))]',
  },
];
const layoutKey = 'rotta-upcoming-moves-layout';
const layout = ref('cards');
const gridColumns = computed(
  () => layoutOptions.find(option => option.id === layout.value)?.columns
);
const dense = computed(() => ['compact', 'mini'].includes(layout.value));
let request = 0;

const chooseLayout = selected => {
  layout.value = selected;
  try {
    localStorage.setItem(layoutKey, selected);
  } catch {
    // Layout switching remains available if storage is blocked.
  }
};

const load = async (nextPage = page.value) => {
  request += 1;
  const version = request;
  loading.value = true;
  error.value = false;
  try {
    const { data } = await api.page(nextPage, pickupSort.value);
    if (version !== request) return;
    items.value = data.items;
    total.value = data.total;
    page.value = data.page;
    hasMore.value = data.has_more;
  } catch {
    if (version === request) error.value = true;
  } finally {
    if (version === request) loading.value = false;
  }
};

const complete = async item => {
  if (completing.value) return;
  completing.value = item.id;
  try {
    const { data } = await api.complete(item.id, item);
    store.dispatch('conversationLabels/setConversationLabel', {
      id: item.id,
      data: data.labels,
    });
    items.value = items.value.filter(row => row.id !== item.id);
    store.dispatch('labels/get', { forceNetwork: true });
    announcePickupChange();
    useAlert(t('ROTTA_PICKUP.COMPLETE_OK'));
  } catch (err) {
    useAlert(err.response?.data?.error || t('ROTTA_PICKUP.COMPLETE_ERROR'));
    load();
  } finally {
    completing.value = null;
  }
};

const fillRoute = async item => {
  if (fillingRoute.value) return;
  fillingRoute.value = item.id;
  try {
    const { data } = await ConversationAiAPI.profile(item.id, {
      routeOnly: true,
    });
    const { origin, destination } = data.profile || {};
    const row = items.value.find(move => move.id === item.id);
    if (row) row.route = { origin, destination };
    useAlert(
      origin && destination
        ? t('ROTTA_PICKUP.ROUTE_SAVED')
        : t('ROTTA_PICKUP.ROUTE_INCOMPLETE')
    );
  } catch (err) {
    useAlert(err.response?.data?.error || t('ROTTA_PICKUP.ROUTE_ERROR'));
  } finally {
    fillingRoute.value = null;
  }
};

const openConversation = id => ({
  name: 'conversations_through_label',
  params: {
    accountId: route.params.accountId,
    label: 'clientes-fechados',
    conversation_id: id,
  },
});

// Colour carries urgency only: today is red, the next two days amber,
// later dates stay neutral and collected moves are muted.
const timingTone = item => {
  if (item.pickup_overdue) return 'text-n-slate-11';
  if (item.days_until === 0) return 'text-n-ruby-11';
  if (item.days_until > 0 && item.days_until <= 2) return 'text-n-amber-11';
  return 'text-n-slate-12';
};

const timing = item => {
  if (item.pickup_overdue) return t('ROTTA_PICKUP.COLLECTED');
  if (item.days_until === 0)
    return isFlexiblePickup(item)
      ? t('ROTTA_PICKUP.WINDOW_TODAY')
      : t('ROTTA_PICKUP.TODAY');
  if (item.days_until > 0)
    return item.days_until === 1
      ? t('ROTTA_PICKUP.ONE_DAY')
      : t('ROTTA_PICKUP.COLLECTION_COUNTDOWN', { days: item.days_until });
  return t('ROTTA_PICKUP.WINDOW_STARTED');
};

const refresh = () => {
  if (!document.hidden && !loading.value) load();
};

onMounted(() => {
  try {
    const savedLayout = localStorage.getItem(layoutKey);
    if (layoutOptions.some(option => option.id === savedLayout)) {
      layout.value = savedLayout;
    }
  } catch {
    // Keep the default layout if storage is blocked.
  }
  load();
  window.addEventListener('focus', refresh);
});
onUnmounted(() => window.removeEventListener('focus', refresh));
watch(pickupRevision, () => load());
watch(pickupSort, () => load(1));
watch(
  () => route.params.accountId,
  () => {
    items.value = [];
    load(1);
  }
);
</script>

<template>
  <section class="h-full min-w-0 flex-1 overflow-y-auto bg-n-background">
    <div class="w-full px-4 py-5 sm:px-7 sm:py-7 2xl:px-10">
      <header class="mb-6 flex flex-wrap items-end justify-between gap-4">
        <div class="min-w-0">
          <h1 class="m-0 text-xl font-semibold text-n-slate-12">
            {{ $t('ROTTA_PICKUP.TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-n-slate-11">
            {{ $t('ROTTA_PICKUP.SUBTITLE') }}
            <span v-if="items.length" class="tabular-nums">
              {{ `· ${$t('ROTTA_PICKUP.COUNT', total)}` }}
            </span>
          </p>
        </div>
        <div class="flex min-w-0 flex-wrap items-center gap-2">
          <PickupSortButton v-model="pickupSort" class="h-8 bg-n-solid-1" />
          <div
            role="group"
            :aria-label="$t('ROTTA_PICKUP.LAYOUT')"
            class="flex min-w-0 flex-wrap gap-0.5 rounded-lg bg-n-alpha-2 p-0.5"
          >
            <button
              v-for="option in layoutOptions"
              :key="option.id"
              type="button"
              :aria-pressed="layout === option.id"
              :title="option.title()"
              class="inline-flex h-7 items-center gap-1.5 rounded-md px-2 text-xs font-medium focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
              :class="
                layout === option.id
                  ? 'bg-n-solid-1 text-n-slate-12 shadow-sm'
                  : 'text-n-slate-11 hover:text-n-slate-12'
              "
              @click="chooseLayout(option.id)"
            >
              <Icon :icon="option.icon" class="size-3.5" />
              <span class="hidden xl:inline">{{ option.title() }}</span>
            </button>
          </div>
          <button
            type="button"
            :disabled="loading"
            class="inline-flex h-8 items-center gap-1.5 rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm font-medium text-n-slate-12 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-50"
            @click="load()"
          >
            <Icon
              icon="i-lucide-refresh-cw"
              class="size-3.5 text-n-slate-11"
              :class="{ 'animate-spin': loading }"
            />
            {{ $t('ROTTA_PICKUP.REFRESH') }}
          </button>
        </div>
      </header>
      <p v-if="error" role="alert" class="mb-3 text-sm text-n-ruby-11">
        {{ $t('ROTTA_PICKUP.LOAD_ERROR') }}
      </p>
      <p
        v-if="loading && !items.length"
        role="status"
        class="text-sm text-n-slate-11"
      >
        {{ $t('ROTTA_PICKUP.LOADING_PICKUPS') }}
      </p>
      <div
        v-if="!loading && !error && !items.length"
        class="rounded-xl border border-dashed border-n-weak px-6 py-10 text-center text-sm text-n-slate-11"
      >
        <Icon
          icon="i-lucide-truck"
          class="mx-auto mb-3 block size-6 text-n-slate-10"
        />
        {{ $t('ROTTA_PICKUP.EMPTY') }}
      </div>
      <ul class="m-0 grid list-none gap-3 p-0" :class="gridColumns">
        <li
          v-for="item in items"
          :key="item.id"
          class="flex min-w-0 flex-col rounded-xl border border-n-weak bg-n-solid-1 transition-colors hover:border-n-strong"
          :class="{
            'gap-4 p-5 sm:p-6': layout === 'large',
            'gap-4 p-4': layout === 'cards' || layout === 'list',
            'gap-3 p-3': layout === 'compact',
            'gap-2.5 p-3': layout === 'mini',
          }"
        >
          <div
            class="grid min-w-0 gap-4"
            :class="{
              'lg:grid-cols-[minmax(0,1fr)_minmax(0,2fr)] lg:items-center':
                layout === 'list',
              'gap-3': dense,
            }"
          >
            <div
              class="flex min-w-0 items-start justify-between gap-x-3 gap-y-1"
              :class="{ 'flex-col': dense || layout === 'list' }"
            >
              <RouterLink
                :to="openConversation(item.id)"
                :title="$t('ROTTA_PICKUP.OPEN_CHAT')"
                class="group min-w-0 max-w-full flex-1 rounded-md text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
              >
                <span
                  class="block break-words font-semibold leading-snug group-hover:text-n-brand"
                  :class="{
                    'text-lg': layout === 'large',
                    'text-base': layout === 'cards' || layout === 'list',
                    'text-sm': dense,
                  }"
                >
                  {{ splitPickupName(item.name, item.date_label)[0] }}
                </span>
                <span
                  v-if="item.phone"
                  class="mt-0.5 flex items-center gap-1 text-xs tabular-nums text-n-slate-11"
                >
                  <Icon
                    icon="i-ri-whatsapp-line"
                    class="size-3.5 shrink-0 text-n-slate-10"
                  />
                  {{ item.phone }}
                </span>
              </RouterLink>
              <p
                class="m-0 flex max-w-full shrink-0 items-center gap-1.5 text-sm font-semibold leading-snug tabular-nums"
                :class="timingTone(item)"
                :title="
                  item.pickup_overdue ? $t('ROTTA_PICKUP.PAST') : undefined
                "
              >
                <Icon
                  :icon="
                    item.pickup_overdue ? 'i-lucide-check' : 'i-lucide-clock-3'
                  "
                  class="size-3.5 shrink-0"
                />
                <span class="min-w-0 break-words">{{ timing(item) }}</span>
              </p>
            </div>
            <div class="grid min-w-0" :class="dense ? 'gap-3' : 'gap-4'">
              <div class="min-w-0">
                <dl
                  class="m-0 grid min-w-0 grid-cols-[minmax(0,1fr)_auto_minmax(0,1fr)] items-end gap-x-2"
                >
                  <template
                    v-for="(field, index) in routeFields"
                    :key="field.key"
                  >
                    <Icon
                      v-if="index === 1"
                      icon="i-lucide-arrow-right"
                      class="mb-0.5 size-3.5 text-n-slate-9"
                      aria-hidden="true"
                    />
                    <div class="min-w-0">
                      <dt class="text-xs text-n-slate-11">
                        {{ field.title }}
                      </dt>
                      <dd
                        class="m-0 mt-0.5 break-words text-sm font-medium"
                        :class="
                          item.route?.[field.key]
                            ? 'text-n-slate-12'
                            : 'text-n-slate-10'
                        "
                      >
                        {{
                          item.route?.[field.key] || $t('ROTTA_PICKUP.PENDING')
                        }}
                      </dd>
                    </div>
                  </template>
                </dl>
                <button
                  v-if="!item.route?.origin || !item.route?.destination"
                  type="button"
                  class="-ms-1 mt-1 inline-flex min-h-7 items-center gap-1 rounded-md px-1 text-xs font-medium text-n-brand hover:bg-n-alpha-2 disabled:opacity-50"
                  :disabled="Boolean(fillingRoute)"
                  @click="fillRoute(item)"
                >
                  <Icon icon="i-lucide-sparkles" class="size-3.5" />
                  {{
                    fillingRoute === item.id
                      ? $t('ROTTA_PICKUP.READING_ROUTE')
                      : $t('ROTTA_PICKUP.FILL_ROUTE')
                  }}
                </button>
              </div>
              <dl
                class="m-0 grid min-w-0 grid-cols-2 gap-x-4 border-t border-n-weak"
                :class="dense ? 'pt-2.5' : 'pt-3'"
              >
                <div class="min-w-0">
                  <dt class="flex items-center gap-1 text-xs text-n-slate-11">
                    <Icon
                      icon="i-lucide-calendar-days"
                      class="size-3.5 shrink-0 text-n-slate-10"
                    />
                    {{ $t('ROTTA_PICKUP.COLLECTION_SHORT') }}
                  </dt>
                  <dd
                    class="m-0 mt-0.5 break-words font-semibold leading-snug tabular-nums text-n-slate-12"
                    :class="layout === 'mini' ? 'text-xs' : 'text-sm'"
                  >
                    {{ pickupDateLabel(item.starts_on, item.ends_on) }}
                  </dd>
                </div>
                <div class="min-w-0">
                  <dt class="flex items-center gap-1 text-xs text-n-slate-11">
                    <Icon
                      icon="i-lucide-package-check"
                      class="size-3.5 shrink-0 text-n-slate-10"
                    />
                    {{ $t('ROTTA_PICKUP.DELIVERY_SHORT') }}
                  </dt>
                  <dd
                    v-if="item.delivery_on"
                    class="m-0 mt-0.5 break-words font-semibold leading-snug tabular-nums text-n-slate-12"
                    :class="layout === 'mini' ? 'text-xs' : 'text-sm'"
                  >
                    {{ pickupDateLabel(item.delivery_on) }}
                  </dd>
                  <dd
                    v-else
                    class="m-0 mt-0.5 flex flex-wrap items-center gap-1 text-sm text-n-slate-10"
                  >
                    {{ $t('ROTTA_PICKUP.PENDING') }}
                    <button
                      type="button"
                      class="grid size-6 shrink-0 place-items-center rounded-md text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
                      :aria-label="$t('ROTTA_PICKUP.ADD_DELIVERY')"
                      :title="$t('ROTTA_PICKUP.ADD_DELIVERY')"
                      @click="
                        editPickupDates(item.id, store, { focusDelivery: true })
                      "
                    >
                      <Icon icon="i-lucide-plus" class="size-3.5" />
                    </button>
                  </dd>
                </div>
              </dl>
              <HubTrail
                :contact="hubContact(item)"
                closed
                class="border-t border-n-weak"
                :class="dense ? 'pt-2.5' : 'pt-3'"
              />
            </div>
          </div>
          <details
            v-if="item.note && layout === 'mini'"
            class="min-w-0 text-xs text-n-slate-11"
          >
            <summary class="cursor-pointer font-medium">
              {{ $t('ROTTA_PICKUP.NOTE') }}
            </summary>
            <p class="mt-1 break-words">{{ item.note }}</p>
          </details>
          <p
            v-else-if="item.note"
            class="m-0 break-words text-sm leading-relaxed text-n-slate-11 line-clamp-3"
            :title="item.note"
          >
            {{ item.note }}
          </p>
          <div
            class="mt-auto flex flex-wrap items-center justify-end gap-1.5 border-t border-n-weak"
            :class="dense ? 'pt-2.5' : 'pt-3'"
          >
            <button
              type="button"
              :aria-label="$t('ROTTA_PICKUP.EDIT_DATES')"
              class="me-auto h-8 rounded-lg font-medium text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
              :class="dense ? 'px-2 text-xs' : 'px-2.5 text-sm'"
              @click="editPickupDates(item.id, store)"
            >
              {{
                dense
                  ? $t('ROTTA_PICKUP.EDIT_SHORT')
                  : $t('ROTTA_PICKUP.EDIT_DATES')
              }}
            </button>
            <button
              type="button"
              :disabled="Boolean(completing)"
              :aria-label="$t('ROTTA_PICKUP.COMPLETE')"
              class="h-8 rounded-lg border border-n-weak bg-n-solid-1 font-medium text-n-slate-12 hover:bg-n-alpha-2 disabled:opacity-50"
              :class="dense ? 'px-2 text-xs' : 'px-3 text-sm'"
              @click="complete(item)"
            >
              {{
                completing === item.id
                  ? $t('ROTTA_PICKUP.COMPLETING')
                  : dense
                    ? $t('ROTTA_PICKUP.COMPLETE_SHORT')
                    : $t('ROTTA_PICKUP.COMPLETE')
              }}
            </button>
            <button
              v-if="isFlexiblePickup(item)"
              type="button"
              :aria-label="$t('ROTTA_PICKUP.CONFIRM_DATE')"
              class="h-8 rounded-lg bg-n-brand font-medium text-white hover:brightness-110"
              :class="dense ? 'px-2 text-xs' : 'px-3 text-sm'"
              @click="editPickupDates(item.id, store, { confirmWindow: true })"
            >
              {{
                dense
                  ? $t('ROTTA_PICKUP.CONFIRM_SHORT')
                  : $t('ROTTA_PICKUP.CONFIRM_DATE')
              }}
            </button>
          </div>
        </li>
      </ul>
      <nav
        v-if="page > 1 || hasMore"
        :aria-label="$t('ROTTA_PICKUP.PAGINATION')"
        class="mt-6 flex items-center justify-between gap-3 text-sm text-n-slate-11"
      >
        <button
          type="button"
          :disabled="page === 1 || loading"
          class="h-8 rounded-lg border border-n-weak bg-n-solid-1 px-3 font-medium text-n-slate-12 hover:bg-n-alpha-2 disabled:opacity-50"
          @click="load(page - 1)"
        >
          {{ $t('ROTTA_PICKUP.PREV') }}
        </button>
        <span class="tabular-nums">{{
          $t('ROTTA_PICKUP.PAGE', { page })
        }}</span>
        <button
          type="button"
          :disabled="!hasMore || loading"
          class="h-8 rounded-lg border border-n-weak bg-n-solid-1 px-3 font-medium text-n-slate-12 hover:bg-n-alpha-2 disabled:opacity-50"
          @click="load(page + 1)"
        >
          {{ $t('ROTTA_PICKUP.NEXT') }}
        </button>
      </nav>
    </div>
  </section>
</template>

<script setup>
import { computed, defineAsyncComponent, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import HubSeal from './HubSeal.vue';
import HubRoute from './HubRoute.vue';
import InventorySheet from './InventorySheet.vue';
import {
  dialogTitle,
  docName,
  docStateText,
  roleName,
  signerText,
  signerTone,
} from './hubText';
import {
  formatHubPhone,
  hubDayLabel,
  hubDoc,
  hubDocUrl,
  hubWrongNumber,
  hubTimeLabel,
  hubTone,
  openHub,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';
import { formatMoney } from 'dashboard/helper/driverGroup';
import GoogleMapsButton from 'dashboard/components-next/RottaMap/GoogleMapsButton.vue';
import { routeFromProfile } from 'dashboard/helper/rottaRouteMap';
import { shortPlace } from 'dashboard/helper/rottaRoute';
import { formatLocalPhone, localPhone } from 'dashboard/helper/rottaPhone';

// Asks before leaving the chat for the hub, and shows the document as the hub
// sees it. Reads the contact live, so a signature that lands while the dialog
// is open updates it in place.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  closed: { type: Boolean, default: false },
});

const DriverGroupCard = defineAsyncComponent(
  () => import('./DriverGroupCard.vue')
);

const { t } = useI18n();
const dialogRef = ref(null);
const inventorySheet = ref(null);
// Each hub trail has its own dialog: the sheet is only created on first use.
const sheetMounted = ref(false);
const freightId = ref('');
const docKey = ref('contract');
const reminding = ref(false);
// Cancel a document still waiting for signatures (asks first) and download
// its PDF as sent or, once everyone signed, the signed one.
const cancelAsk = ref(false);
const canceling = ref(false);
const downloading = ref('');
// The driver linked to this freight, for "Desvincular" on the OS and inventory.
const linked = ref(null);
const linkedLoading = ref(false);
const unlinkAsk = ref(false);
const unlinking = ref(false);
const unlinkedName = ref('');

const TONE_TEXT = {
  signed: 'text-n-teal-11',
  partial: 'text-n-teal-11',
  waiting: 'text-n-amber-11',
  alert: 'text-n-ruby-11',
  idle: 'text-n-slate-11',
};

const SIGNER_ICONS = {
  signed: 'i-lucide-check',
  viewed: 'i-lucide-eye',
  refused: 'i-lucide-x',
  missing: 'i-lucide-minus',
};

const trail = computed(() => readHubTrail(props.contact));
const freight = computed(
  () =>
    trail.value?.freights.find(item => item.id === freightId.value) || {
      id: freightId.value,
      docs: {},
    }
);
const doc = computed(() => hubDoc(freight.value, docKey.value));
const tone = computed(() => hubTone(doc.value.state));
const wrongNumber = computed(() =>
  hubWrongNumber(doc.value, props.contact?.phone_number)
);
const canCancel = computed(() =>
  Boolean(doc.value.can_remind && doc.value.envelope_id)
);
// A reminder would go to the same wrong number again: cancel and re-send.
const canRemind = computed(() => canCancel.value && !wrongNumber.value);
const canDownload = computed(() =>
  Boolean(doc.value.envelope_id && doc.value.state !== 'archived')
);
const canDownloadSigned = computed(
  () => canDownload.value && doc.value.state === 'signed'
);

const title = computed(() => dialogTitle(t, docKey.value));
const description = computed(() => {
  const tab = docName(t, docKey.value, true);
  const day = hubDayLabel(freight.value.collection_date);
  return day
    ? t('ROTTA_HUB.DIALOG.DESCRIPTION', { tab, day })
    : t('ROTTA_HUB.DIALOG.DESCRIPTION_NO_DATE', { tab });
});

const meta = computed(() => {
  const {
    sent_at: sentAt,
    deadline_at: deadlineAt,
    done_at: doneAt,
  } = doc.value;
  const items = [];
  if (sentAt) {
    items.push(t('ROTTA_HUB.META.SENT', { day: hubDayLabel(sentAt) }));
  }
  if (doc.value.state === 'signed' && doneAt) {
    items.push(
      t('ROTTA_HUB.META.DONE', {
        day: hubDayLabel(doneAt),
        time: hubTimeLabel(doneAt),
      })
    );
  } else if (deadlineAt) {
    items.push(t('ROTTA_HUB.META.DEADLINE', { day: hubDayLabel(deadlineAt) }));
  }
  return items;
});

// The freight at a glance: code, route, dates and the driver's price.
const profile = computed(
  () => props.contact?.custom_attributes?.rotta_move_profile || {}
);
const mapRoute = computed(() => routeFromProfile(profile.value));
const summary = computed(() => {
  const rows = [];
  const route = [profile.value.origin, profile.value.destination]
    .map(place => shortPlace(place || '').trim())
    .filter(Boolean);
  if (route.length)
    rows.push({
      key: 'route',
      label: t('ROTTA_HUB.DIALOG.SUMMARY.ROUTE'),
      value: route.join(' → '),
      icon: 'i-lucide-route',
      wide: true,
    });
  if (freight.value.code)
    rows.push({
      key: 'code',
      label: t('ROTTA_HUB.DIALOG.SUMMARY.CODE'),
      value: freight.value.code,
      icon: 'i-lucide-hash',
    });
  if (freight.value.collection_date)
    rows.push({
      key: 'pickup',
      label: t('ROTTA_HUB.DIALOG.SUMMARY.PICKUP'),
      value: hubDayLabel(freight.value.collection_date),
      icon: 'i-lucide-package-open',
    });
  if (freight.value.delivery_date)
    rows.push({
      key: 'delivery',
      label: t('ROTTA_HUB.DIALOG.SUMMARY.DELIVERY'),
      value: hubDayLabel(freight.value.delivery_date),
      icon: 'i-lucide-flag',
    });
  const driverValue = formatMoney(profile.value.driver_value);
  if (driverValue && props.closed)
    rows.push({
      key: 'driver-value',
      label: t('ROTTA_HUB.DIALOG.SUMMARY.DRIVER_VALUE'),
      value: driverValue,
      icon: 'i-lucide-wallet',
    });
  // Two columns: an odd last item takes the whole row, so no gap is left.
  const halves = rows.filter(row => !row.wide).length;
  if (halves % 2) rows[rows.length - 1].wide = true;
  return rows;
});

const signerIcon = status => SIGNER_ICONS[status] || 'i-lucide-clock-3';

// An inventory not sent yet (or one that has to be redone) is filled from
// the chat: the driver's documents go in the inventory pop-up.
const FILL_IN_CHAT = [
  'missing',
  'refused',
  'expired',
  'failed',
  'canceled',
  'archived',
];
// Only for a closed client (label Clientes Fechados).
const fillsInChat = computed(
  () =>
    props.closed &&
    docKey.value === 'inventory' &&
    FILL_IN_CHAT.includes(doc.value.state)
);

const DRIVER_DOCS = ['inventory', 'service_order'];
const showsDriver = computed(
  () =>
    props.closed &&
    Boolean(freightId.value) &&
    DRIVER_DOCS.includes(docKey.value)
);
const linkedDriver = computed(() => linked.value?.driver || null);
const linkedPlate = computed(() =>
  [linkedDriver.value?.plate, linkedDriver.value?.model]
    .filter(Boolean)
    .join(' · ')
);

const driverPhone = computed(() =>
  formatLocalPhone(linkedDriver.value?.phone || '')
);
const driverWhatsapp = computed(() => {
  const digits = localPhone(linkedDriver.value?.phone || '');
  return digits ? `https://wa.me/55${digits}` : '';
});
const driverInitials = computed(() =>
  String(linkedDriver.value?.name || '')
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(part => part[0])
    .join('')
    .toUpperCase()
);
const driverTrips = computed(() => {
  const trips = Number(linkedDriver.value?.trips || 0);
  return trips
    ? t('ROTTA_HUB.DIALOG.DRIVER_TRIPS', { count: trips }, trips)
    : t('ROTTA_HUB.DIALOG.DRIVER_FIRST_TRIP');
});
const driverFiles = computed(() => Number(linked.value?.files || 0));

const loadLinked = async () => {
  const id = freightId.value;
  if (!showsDriver.value || !props.contact?.id) return;
  linkedLoading.value = true;
  try {
    const { data } = await RottaHubAPI.freightDriver(props.contact.id, id);
    if (freightId.value === id) linked.value = data;
  } catch (error) {
    if (freightId.value === id) linked.value = null;
  } finally {
    if (freightId.value === id) linkedLoading.value = false;
  }
};

// Switching to the OS or the inventory inside the dialog loads the driver once.
watch(docKey, () => {
  unlinkAsk.value = false;
  cancelAsk.value = false;
  if (showsDriver.value && linked.value === null && !linkedLoading.value) {
    loadLinked();
  }
});

const unlink = async () => {
  if (unlinking.value || !linkedDriver.value) return;
  const { name } = linkedDriver.value;
  unlinking.value = true;
  try {
    await RottaHubAPI.unlinkFreightDriver(props.contact.id, freightId.value);
    linked.value = { driver: null, files: 0 };
    unlinkAsk.value = false;
    unlinkedName.value = name || t('ROTTA_HUB.DIALOG.DRIVER_FALLBACK');
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.INVENTORY.LINKED.ERROR')
    );
  } finally {
    unlinking.value = false;
  }
};

const openSheet = async () => {
  sheetMounted.value = true;
  await nextTick();
  inventorySheet.value?.open(freight.value);
};

const openInventory = () => {
  dialogRef.value?.close();
  openSheet();
};

const open = (nextFreightId, nextDocKey) => {
  freightId.value = nextFreightId || '';
  docKey.value = nextDocKey || 'contract';
  unlinkAsk.value = false;
  cancelAsk.value = false;
  unlinkedName.value = '';
  linked.value = null;
  if (fillsInChat.value) openSheet();
  else {
    dialogRef.value?.open();
    loadLinked();
  }
};

const close = () => dialogRef.value?.close();

const goToHub = () => {
  openHub(hubDocUrl(trail.value?.hubUrl, freightId.value, docKey.value));
  close();
};

const remind = async () => {
  if (!canRemind.value || reminding.value) return;
  reminding.value = true;
  try {
    await RottaHubAPI.remind(props.contact.id, doc.value.envelope_id);
    useAlert(t('ROTTA_HUB.DIALOG.REMINDED'));
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.DIALOG.REMIND_FAILED')
    );
  } finally {
    reminding.value = false;
  }
};

const cancelDocument = async () => {
  if (!canCancel.value || canceling.value) return;
  canceling.value = true;
  try {
    await RottaHubAPI.cancelDocument(props.contact.id, doc.value.envelope_id);
    cancelAsk.value = false;
    useAlert(
      t('ROTTA_HUB.DIALOG.CANCELED', { doc: docName(t, docKey.value, true) })
    );
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.DIALOG.CANCEL_FAILED')
    );
  } finally {
    canceling.value = false;
  }
};

const blobError = async error => {
  try {
    const text = await error?.response?.data?.text?.();
    return JSON.parse(text || '{}').error || '';
  } catch (parseError) {
    return '';
  }
};

const download = async kind => {
  if (!canDownload.value || downloading.value) return;
  downloading.value = kind;
  try {
    const response = await RottaHubAPI.downloadDocument(
      props.contact.id,
      doc.value.envelope_id,
      kind
    );
    const header = response.headers?.['content-disposition'] || '';
    const name =
      header.match(/filename="?([^";]+)"?/)?.[1] || `${docKey.value}.pdf`;
    const url = URL.createObjectURL(response.data);
    const link = document.createElement('a');
    link.href = url;
    link.download = name;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
  } catch (error) {
    useAlert((await blobError(error)) || t('ROTTA_HUB.DIALOG.DOWNLOAD_FAILED'));
  } finally {
    downloading.value = '';
  }
};

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="title"
    :description="description"
    width="3xl"
    overflow-y-auto
    @confirm="goToHub"
  >
    <div class="rotta-hubdoc flex min-w-0 flex-col gap-4">
      <HubRoute
        :freight="freight"
        size="sm"
        interactive
        :current-key="docKey"
        class="-ms-1.5"
        @select="docKey = $event"
      />
      <dl
        v-if="summary.length"
        class="rotta-hubdoc__summary m-0 grid min-w-0 gap-px overflow-hidden rounded-xl sm:grid-cols-2"
      >
        <div
          v-for="row in summary"
          :key="row.key"
          class="flex min-w-0 items-start gap-2.5 bg-n-solid-1 px-3.5 py-2.5"
          :class="{ 'sm:col-span-2': row.wide }"
        >
          <span
            class="mt-0.5 size-4 shrink-0 text-n-slate-10"
            :class="row.icon"
            aria-hidden="true"
          />
          <div class="min-w-0 flex-1">
            <dt class="text-xs text-n-slate-11">{{ row.label }}</dt>
            <dd class="m-0 truncate text-sm font-medium text-n-slate-12">
              {{ row.value }}
            </dd>
          </div>
          <GoogleMapsButton
            v-if="row.key === 'route'"
            variant="icon"
            :origin="mapRoute.origin"
            :destination="mapRoute.destination"
            :title="contact.name"
            class="self-center"
          />
        </div>
      </dl>
      <div
        class="grid min-w-0 gap-4"
        :class="{ 'md:grid-cols-2': showsDriver }"
      >
        <section
          class="flex min-w-0 gap-3.5 rounded-xl bg-n-alpha-1 p-4 ring-1 ring-inset ring-n-weak"
        >
          <HubSeal :state="doc.state" size="lg" />
          <div class="min-w-0 flex-1">
            <p class="m-0 text-sm font-semibold leading-5 text-n-slate-12">
              {{ docName(t, docKey, true) }}
            </p>
            <p class="m-0 text-sm leading-5" :class="TONE_TEXT[tone]">
              {{ docStateText(t, doc) }}
            </p>
            <p
              v-if="doc.state === 'missing'"
              class="m-0 mt-3 text-sm leading-relaxed text-n-slate-11"
            >
              {{ t('ROTTA_HUB.DIALOG.MISSING') }}
            </p>
            <ul
              v-else-if="doc.signers?.length"
              class="m-0 mt-3 flex list-none flex-col gap-2 border-t border-n-weak p-0 pt-3"
            >
              <li
                v-for="signer in doc.signers"
                :key="signer.role"
                class="flex min-w-0 flex-wrap items-center justify-between gap-x-3 gap-y-0.5 text-sm"
              >
                <span class="text-n-slate-11">
                  {{ roleName(t, signer.role) }}
                </span>
                <span
                  class="flex items-center gap-1.5 font-medium tabular-nums"
                  :class="TONE_TEXT[signerTone(signer.status)]"
                >
                  <span
                    class="size-3.5 shrink-0"
                    :class="signerIcon(signer.status)"
                    aria-hidden="true"
                  />
                  {{ signerText(t, signer) }}
                </span>
                <span
                  v-if="formatHubPhone(signer.phone)"
                  class="basis-full text-xs tabular-nums text-n-slate-10"
                >
                  {{
                    t('ROTTA_HUB.DIALOG.SENT_TO', {
                      phone: formatHubPhone(signer.phone),
                    })
                  }}
                </span>
              </li>
            </ul>
            <div
              v-if="wrongNumber"
              role="alert"
              class="mt-3 flex gap-2 rounded-lg bg-n-ruby-2 p-3 text-sm leading-snug text-n-ruby-11 ring-1 ring-inset ring-n-ruby-5"
            >
              <span
                class="i-lucide-phone-off mt-0.5 size-4 shrink-0"
                aria-hidden="true"
              />
              <span class="min-w-0 break-words">
                {{ t('ROTTA_HUB.DIALOG.WRONG_NUMBER', wrongNumber) }}
              </span>
            </div>
            <p
              v-if="meta.length"
              class="m-0 mt-3 flex flex-wrap gap-x-4 gap-y-1 text-xs tabular-nums text-n-slate-11"
            >
              <span v-for="item in meta" :key="item">{{ item }}</span>
            </p>
            <div
              v-if="canDownload || canCancel"
              class="mt-3 flex flex-wrap gap-2 border-t border-n-weak pt-3"
            >
              <Button
                v-if="canDownload"
                type="button"
                variant="faded"
                color="slate"
                size="sm"
                icon="i-lucide-file-down"
                :label="t('ROTTA_HUB.DIALOG.DOWNLOAD_ORIGINAL')"
                :is-loading="downloading === 'original'"
                :disabled="Boolean(downloading)"
                @click="download('original')"
              />
              <Button
                v-if="canDownloadSigned"
                type="button"
                variant="faded"
                color="teal"
                size="sm"
                icon="i-lucide-file-check-2"
                :label="t('ROTTA_HUB.DIALOG.DOWNLOAD_SIGNED')"
                :is-loading="downloading === 'signed'"
                :disabled="Boolean(downloading)"
                @click="download('signed')"
              />
              <Button
                v-if="canCancel && !cancelAsk"
                type="button"
                variant="ghost"
                color="ruby"
                size="sm"
                icon="i-lucide-file-x-2"
                :label="t('ROTTA_HUB.DIALOG.CANCEL_SEND')"
                @click="cancelAsk = true"
              />
            </div>
            <div
              v-if="canCancel && cancelAsk"
              role="alertdialog"
              aria-labelledby="hub-cancel-ask"
              aria-describedby="hub-cancel-detail"
              class="mt-3 flex flex-col gap-2 rounded-lg bg-n-ruby-2 p-3 ring-1 ring-inset ring-n-ruby-5"
            >
              <p
                id="hub-cancel-ask"
                class="m-0 text-sm font-semibold text-n-ruby-12"
              >
                {{ t('ROTTA_HUB.DIALOG.CANCEL_ASK') }}
              </p>
              <p
                id="hub-cancel-detail"
                class="m-0 text-xs leading-relaxed text-n-slate-12"
              >
                {{ t('ROTTA_HUB.DIALOG.CANCEL_DETAIL') }}
              </p>
              <div class="flex justify-end gap-2">
                <Button
                  type="button"
                  variant="faded"
                  color="slate"
                  size="sm"
                  :label="t('ROTTA_HUB.DIALOG.CANCEL_KEEP')"
                  :disabled="canceling"
                  @click="cancelAsk = false"
                />
                <Button
                  type="button"
                  color="ruby"
                  size="sm"
                  :label="t('ROTTA_HUB.DIALOG.CANCEL_CONFIRM')"
                  :is-loading="canceling"
                  :disabled="canceling"
                  @click="cancelDocument"
                />
              </div>
            </div>
          </div>
        </section>
        <section
          v-if="showsDriver"
          class="flex min-w-0 flex-col gap-3 rounded-xl p-4 ring-1 ring-inset ring-n-weak"
          :aria-busy="linkedLoading || unlinking"
        >
          <p v-if="linkedLoading" class="m-0 text-sm text-n-slate-11">
            {{ t('ROTTA_HUB.INVENTORY.LINKED.LOADING') }}
          </p>
          <template v-else-if="unlinkedName">
            <p class="m-0 text-sm leading-relaxed text-n-teal-11" role="status">
              {{ t('ROTTA_HUB.DIALOG.DRIVER_DONE', { name: unlinkedName }) }}
            </p>
            <Button
              type="button"
              variant="faded"
              color="blue"
              icon="i-lucide-user-plus"
              :label="t('ROTTA_HUB.DIALOG.DRIVER_NEW')"
              class="self-start"
              @click="openInventory"
            />
          </template>
          <template v-else-if="linkedDriver">
            <p class="m-0 text-xs font-medium text-n-slate-11">
              {{ t('ROTTA_HUB.INVENTORY.LINKED.LABEL') }}
            </p>
            <div class="flex min-w-0 items-center gap-3">
              <span class="rotta-hubdoc__avatar" aria-hidden="true">
                {{ driverInitials || '?' }}
              </span>
              <div class="min-w-0">
                <p class="m-0 truncate text-sm font-semibold text-n-slate-12">
                  {{ linkedDriver.name }}
                </p>
                <a
                  v-if="driverWhatsapp"
                  :href="driverWhatsapp"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="inline-flex items-center gap-1 text-xs tabular-nums text-n-teal-11 hover:underline"
                >
                  <span
                    class="i-ph-whatsapp-logo size-3.5"
                    aria-hidden="true"
                  />
                  {{ driverPhone }}
                </a>
              </div>
            </div>
            <ul class="m-0 flex list-none flex-col gap-1.5 p-0 text-sm">
              <li
                v-if="linkedPlate"
                class="flex items-center gap-2 text-n-slate-12"
              >
                <span
                  class="i-lucide-truck size-4 shrink-0 text-n-slate-10"
                  aria-hidden="true"
                />
                <span class="truncate tabular-nums">{{ linkedPlate }}</span>
              </li>
              <li class="flex items-center gap-2 text-n-slate-12">
                <span
                  class="i-lucide-map size-4 shrink-0 text-n-slate-10"
                  aria-hidden="true"
                />
                {{ driverTrips }}
              </li>
              <li class="flex items-center gap-2 text-n-slate-12">
                <span
                  class="i-lucide-file-check-2 size-4 shrink-0 text-n-slate-10"
                  aria-hidden="true"
                />
                {{
                  t(
                    'ROTTA_HUB.DIALOG.DRIVER_FILES',
                    { count: driverFiles },
                    driverFiles
                  )
                }}
              </li>
            </ul>
            <div class="flex">
              <Button
                v-if="!unlinkAsk"
                type="button"
                variant="ghost"
                color="ruby"
                size="sm"
                icon="i-lucide-user-minus"
                :label="t('ROTTA_HUB.INVENTORY.LINKED.UNLINK')"
                @click="unlinkAsk = true"
              />
            </div>
            <div
              v-if="unlinkAsk"
              role="alertdialog"
              aria-labelledby="hub-unlink-ask"
              aria-describedby="hub-unlink-detail"
              class="flex flex-col gap-2 rounded-lg bg-n-ruby-2 p-3 ring-1 ring-inset ring-n-ruby-5"
            >
              <p
                id="hub-unlink-ask"
                class="m-0 text-sm font-semibold text-n-ruby-12"
              >
                {{
                  t('ROTTA_HUB.INVENTORY.LINKED.ASK', {
                    name: linkedDriver.name,
                  })
                }}
              </p>
              <p
                id="hub-unlink-detail"
                class="m-0 text-xs leading-relaxed text-n-slate-12"
              >
                {{ t('ROTTA_HUB.INVENTORY.LINKED.ASK_DETAIL') }}
                {{ t('ROTTA_HUB.DIALOG.DRIVER_SENT_NOTE') }}
              </p>
              <div class="flex justify-end gap-2">
                <Button
                  type="button"
                  variant="faded"
                  color="slate"
                  size="sm"
                  :label="t('ROTTA_HUB.INVENTORY.LINKED.CANCEL')"
                  :disabled="unlinking"
                  @click="unlinkAsk = false"
                />
                <Button
                  type="button"
                  color="ruby"
                  size="sm"
                  :label="t('ROTTA_HUB.INVENTORY.LINKED.CONFIRM')"
                  :is-loading="unlinking"
                  :disabled="unlinking"
                  @click="unlink"
                />
              </div>
            </div>
          </template>
          <template v-else>
            <p class="m-0 text-sm text-n-slate-11">
              {{ t('ROTTA_HUB.INVENTORY.LINKED.NONE') }}
            </p>
            <Button
              type="button"
              variant="faded"
              color="blue"
              icon="i-lucide-user-plus"
              :label="t('ROTTA_HUB.DIALOG.DRIVER_NEW')"
              class="self-start"
              @click="openInventory"
            />
          </template>
        </section>
      </div>
      <DriverGroupCard
        v-if="showsDriver && linkedDriver && !unlinkAsk"
        :contact="contact"
        :driver-phone="linkedDriver.phone || ''"
        :driver-name="linkedDriver.name || ''"
        :start-open="false"
      />
    </div>
    <template #footer>
      <div
        class="flex w-full flex-col-reverse gap-2 sm:flex-row sm:items-center"
      >
        <Button
          v-if="canRemind"
          type="button"
          variant="ghost"
          color="slate"
          icon="i-lucide-bell-ring"
          :label="t('ROTTA_HUB.DIALOG.REMIND')"
          :is-loading="reminding"
          :disabled="reminding"
          class="sm:me-auto"
          @click="remind"
        />
        <Button
          v-if="fillsInChat"
          type="button"
          variant="ghost"
          color="blue"
          icon="i-lucide-file-up"
          :label="t('ROTTA_HUB.INVENTORY.FILL_IN_CHAT')"
          class="sm:me-auto"
          @click="openInventory"
        />
        <div class="flex gap-2 sm:ms-auto">
          <Button
            type="button"
            variant="faded"
            color="slate"
            :label="t('ROTTA_HUB.DIALOG.STAY')"
            class="flex-1 sm:flex-none"
            @click="close"
          />
          <Button
            type="submit"
            color="blue"
            icon="i-lucide-external-link"
            trailing-icon
            :label="t('ROTTA_HUB.DIALOG.OPEN')"
            class="flex-1 sm:flex-none"
          />
        </div>
      </div>
    </template>
  </Dialog>
  <InventorySheet v-if="sheetMounted" ref="inventorySheet" :contact="contact" />
</template>

<style scoped>
.rotta-hubdoc__summary {
  background: rgb(var(--slate-12) / 0.08);
  box-shadow: 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-hubdoc__avatar {
  display: grid;
  flex: 0 0 auto;
  width: 2.75rem;
  height: 2.75rem;
  place-items: center;
  font-size: 0.875rem;
  font-weight: 600;
  color: rgb(var(--teal-11));
  background: rgb(var(--teal-3));
  border-radius: 999px;
}
</style>

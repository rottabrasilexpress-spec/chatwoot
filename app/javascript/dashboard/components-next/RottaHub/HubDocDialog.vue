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
  hubFreightClosed,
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
// Label "Clientes Fechados" or a contract on ClickSign: either one is enough.
const isClosed = computed(
  () => props.closed || hubFreightClosed(freight.value)
);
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
  if (driverValue && isClosed.value)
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
const canFillInChat = computed(
  () =>
    Boolean(freightId.value) &&
    docKey.value === 'inventory' &&
    FILL_IN_CHAT.includes(doc.value.state)
);
// A closed client goes straight to the inventory pop-up; the others see this
// dialog first, with the button to fill it in the chat.
const fillsInChat = computed(() => isClosed.value && canFillInChat.value);

const DRIVER_DOCS = ['inventory', 'service_order'];
const showsDriver = computed(
  () =>
    isClosed.value &&
    Boolean(freightId.value) &&
    DRIVER_DOCS.includes(docKey.value)
);
const linkedDriver = computed(() => linked.value?.driver || null);
const linkedPlate = computed(() =>
  [linkedDriver.value?.plate, linkedDriver.value?.model]
    .filter(Boolean)
    .join(' · ')
);

// O cadastro pode estar sem WhatsApp quando o número foi digitado só no envio
// ao ClickSign: usa o número em que o motorista recebeu o documento.
const signedDriverPhone = computed(() => {
  const keys = ['inventory', 'service_order'];
  for (let i = 0; i < keys.length; i += 1) {
    const signer = (hubDoc(freight.value, keys[i]).signers || []).find(
      item => item.role === 'driver' && item.phone
    );
    if (signer) return signer.phone;
  }
  return '';
});
const driverPhoneRaw = computed(
  () => linkedDriver.value?.phone || signedDriverPhone.value || ''
);
const driverPhone = computed(() => formatLocalPhone(driverPhoneRaw.value));
const driverWhatsapp = computed(() => {
  const digits = localPhone(driverPhoneRaw.value);
  return digits ? `https://wa.me/55${digits}` : '';
});

// ANTT do motorista pela lista oficial (mesma consulta do pop-up do inventário).
const driverRntrc = computed(() =>
  String(linkedDriver.value?.rntrc || '').replace(/\D/g, '')
);
const anttCheck = ref({ rntrc: '', state: '', data: null });
const loadAntt = async rntrc => {
  if (rntrc.length < 6) {
    anttCheck.value = { rntrc: '', state: '', data: null };
    return;
  }
  anttCheck.value = { rntrc, state: 'loading', data: null };
  try {
    const { data } = await RottaHubAPI.anttStatus(rntrc);
    if (anttCheck.value.rntrc !== rntrc) return;
    anttCheck.value = { rntrc, state: 'done', data };
  } catch (error) {
    if (anttCheck.value.rntrc === rntrc) {
      anttCheck.value = { rntrc, state: 'error', data: null };
    }
  }
};
watch(driverRntrc, value => loadAntt(value), { immediate: true });
const anttPill = computed(() => {
  const { state, data } = anttCheck.value;
  if (!state) return null;
  if (state === 'loading') return { tone: 'wait', text: 'Consultando…' };
  if (state === 'error' || !data || ['error', 'invalid'].includes(data.status))
    return { tone: 'muted', text: 'ANTT sem resposta' };
  if (data.status !== 'found') return { tone: 'muted', text: 'Não encontrado' };
  if (data.situacao === 'ATIVO') return { tone: 'ok', text: 'Ativo' };
  if (data.situacao === 'PENDENTE') return { tone: 'warn', text: 'Pendente' };
  const status = String(data.situacao || '').toLowerCase();
  return {
    tone: 'warn',
    text: status.charAt(0).toUpperCase() + status.slice(1),
  };
});

const cnhText = computed(() => {
  const category = linkedDriver.value?.cnh_category;
  const until = linkedDriver.value?.cnh_valid_until;
  const day = until ? hubDayLabel(until) : '';
  const year = until ? String(until).slice(0, 4) : '';
  const parts = [];
  if (category) parts.push(`Categoria ${category}`);
  if (day) parts.push(`válida até ${day}/${year}`);
  return parts.join(' · ');
});
const cnhExpired = computed(() => {
  const until = linkedDriver.value?.cnh_valid_until;
  return Boolean(until) && new Date(`${until}T23:59:59`) < new Date();
});

const copiedKey = ref('');
let copiedTimer = null;
const copyText = async (text, key) => {
  if (!text) return;
  try {
    await navigator.clipboard.writeText(text);
    copiedKey.value = key;
    clearTimeout(copiedTimer);
    copiedTimer = setTimeout(() => {
      copiedKey.value = '';
    }, 1800);
  } catch (error) {
    useAlert('Não foi possível copiar.');
  }
};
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

// Another stop picked on the trail inside the dialog: Inventário goes to its
// own pop-up here too, the same as from the conversation header.
const selectDoc = key => {
  docKey.value = key;
  if (fillsInChat.value) openInventory();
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
        class="max-w-full self-start"
        @select="selectDoc"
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
        <section class="hub-panel flex min-w-0 gap-3.5 p-4">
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
              class="hub-signers m-0 mt-3 list-none p-0"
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
          class="hub-panel flex min-w-0 flex-col gap-3 p-4"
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
            <div class="hub-driver__head">
              <span class="rotta-hubdoc__avatar" aria-hidden="true">
                {{ driverInitials || '?' }}
              </span>
              <div class="min-w-0">
                <p class="hub-driver__eyebrow">
                  {{ t('ROTTA_HUB.INVENTORY.LINKED.LABEL') }}
                </p>
                <p class="hub-driver__name" :title="linkedDriver.name">
                  {{ linkedDriver.name }}
                </p>
              </div>
            </div>
            <p
              v-if="linkedDriver.blocked"
              class="hub-driver__blocked"
              role="alert"
            >
              <span class="i-lucide-octagon-alert size-4" aria-hidden="true" />
              {{ t('ROTTA_HUB.DIALOG.DRIVER_CARD.BLOCKED') }}
            </p>
            <ul class="hub-driver__list">
              <li>
                <span class="hub-driver__tile is-green" aria-hidden="true">
                  <span class="i-ph-whatsapp-logo-fill size-4" />
                </span>
                <div class="hub-driver__text">
                  <span class="hub-driver__label">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.WHATSAPP')
                  }}</span>
                  <span
                    v-if="driverPhone"
                    class="hub-driver__value tabular-nums"
                  >
                    {{ driverPhone }}
                  </span>
                  <span v-else class="hub-driver__value is-empty">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.NO_PHONE')
                  }}</span>
                </div>
                <div v-if="driverPhone" class="hub-driver__actions">
                  <button
                    type="button"
                    class="hub-driver__btn"
                    :aria-label="
                      t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPY_PHONE', {
                        phone: driverPhone,
                      })
                    "
                    @click="copyText(driverPhone, 'phone')"
                  >
                    <span
                      :class="
                        copiedKey === 'phone'
                          ? 'i-lucide-check'
                          : 'i-lucide-copy'
                      "
                      class="size-3.5"
                      aria-hidden="true"
                    />
                    {{
                      copiedKey === 'phone'
                        ? t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPIED')
                        : t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPY')
                    }}
                  </button>
                  <a
                    :href="driverWhatsapp"
                    target="_blank"
                    rel="noopener noreferrer"
                    class="hub-driver__btn is-icon"
                    :aria-label="t('ROTTA_HUB.DIALOG.DRIVER_CARD.OPEN_WA')"
                    :title="t('ROTTA_HUB.DIALOG.DRIVER_CARD.OPEN_WA')"
                  >
                    <span
                      class="i-lucide-message-circle size-3.5"
                      aria-hidden="true"
                    />
                  </a>
                </div>
              </li>
              <li>
                <span class="hub-driver__tile is-amber" aria-hidden="true">
                  <span class="i-lucide-badge-check size-4" />
                </span>
                <div class="hub-driver__text">
                  <span class="hub-driver__label">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.ANTT')
                  }}</span>
                  <span
                    v-if="driverRntrc"
                    class="hub-driver__value tabular-nums"
                  >
                    {{ driverRntrc }}
                    <span
                      v-if="anttPill"
                      class="hub-driver__pill"
                      :class="`is-${anttPill.tone}`"
                    >
                      {{ anttPill.text }}
                    </span>
                  </span>
                  <span v-else class="hub-driver__value is-empty">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.NO_ANTT')
                  }}</span>
                </div>
                <div v-if="driverRntrc" class="hub-driver__actions">
                  <button
                    type="button"
                    class="hub-driver__btn"
                    :aria-label="
                      t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPY_ANTT', {
                        number: driverRntrc,
                      })
                    "
                    @click="copyText(driverRntrc, 'antt')"
                  >
                    <span
                      :class="
                        copiedKey === 'antt'
                          ? 'i-lucide-check'
                          : 'i-lucide-copy'
                      "
                      class="size-3.5"
                      aria-hidden="true"
                    />
                    {{
                      copiedKey === 'antt'
                        ? t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPIED')
                        : t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPY')
                    }}
                  </button>
                </div>
              </li>
              <li v-if="linkedPlate">
                <span class="hub-driver__tile is-blue" aria-hidden="true">
                  <span class="i-lucide-truck size-4" />
                </span>
                <div class="hub-driver__text">
                  <span class="hub-driver__label">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.VEHICLE')
                  }}</span>
                  <span class="hub-driver__value tabular-nums">{{
                    linkedPlate
                  }}</span>
                </div>
                <div v-if="linkedDriver.plate" class="hub-driver__actions">
                  <button
                    type="button"
                    class="hub-driver__btn"
                    :aria-label="
                      t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPY_PLATE', {
                        plate: linkedDriver.plate,
                      })
                    "
                    @click="copyText(linkedDriver.plate, 'plate')"
                  >
                    <span
                      :class="
                        copiedKey === 'plate'
                          ? 'i-lucide-check'
                          : 'i-lucide-copy'
                      "
                      class="size-3.5"
                      aria-hidden="true"
                    />
                    {{
                      copiedKey === 'plate'
                        ? t('ROTTA_HUB.DIALOG.DRIVER_CARD.COPIED')
                        : t('ROTTA_HUB.DIALOG.DRIVER_CARD.PLATE')
                    }}
                  </button>
                </div>
              </li>
              <li v-if="cnhText">
                <span class="hub-driver__tile is-indigo" aria-hidden="true">
                  <span class="i-lucide-id-card size-4" />
                </span>
                <div class="hub-driver__text">
                  <span class="hub-driver__label">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.CNH')
                  }}</span>
                  <span
                    class="hub-driver__value"
                    :class="{ 'is-warn': cnhExpired }"
                  >
                    {{ cnhText
                    }}{{
                      cnhExpired
                        ? ` · ${t('ROTTA_HUB.DIALOG.DRIVER_CARD.EXPIRED')}`
                        : ''
                    }}
                  </span>
                </div>
              </li>
              <li>
                <span class="hub-driver__tile is-gray" aria-hidden="true">
                  <span class="i-lucide-route size-4" />
                </span>
                <div class="hub-driver__text">
                  <span class="hub-driver__label">{{
                    t('ROTTA_HUB.DIALOG.DRIVER_CARD.WITH_ROTTA')
                  }}</span>
                  <span class="hub-driver__value">
                    {{ driverTrips }} ·
                    {{
                      t(
                        'ROTTA_HUB.DIALOG.DRIVER_FILES',
                        { count: driverFiles },
                        driverFiles
                      )
                    }}
                  </span>
                </div>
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
        :driver-phone="driverPhoneRaw"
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
          v-if="canFillInChat"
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
  width: 3rem;
  height: 3rem;
  place-items: center;
  font-size: 1rem;
  font-weight: 600;
  letter-spacing: 0.02em;
  color: #fff;
  background: linear-gradient(180deg, #a8b3c2, #7d8899);
  border-radius: 999px;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.35);
}

/* Painéis do documento e do motorista: fundo agrupado, como nos Ajustes. */
.hub-panel {
  border-radius: 0.875rem;
  background: rgb(118 118 128 / 0.06);
  box-shadow: inset 0 0 0 1px rgb(15 23 42 / 0.05);
}

:global(.dark .hub-panel) {
  background: rgb(118 118 128 / 0.14);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.06);
}

.hub-signers {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  border-radius: 0.75rem;
  @apply bg-n-solid-1;
  box-shadow:
    0 0 0 1px rgb(15 23 42 / 0.06),
    0 1px 2px rgb(15 23 42 / 0.05);
}

.hub-signers li {
  position: relative;
  padding: 0.55rem 0.7rem;
}

.hub-signers li + li::before {
  position: absolute;
  top: 0;
  right: 0;
  left: 0.7rem;
  height: 1px;
  content: '';
  background: rgb(15 23 42 / 0.07);
}

:global(.dark .hub-signers) {
  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.08);
}

:global(.dark .hub-signers li + li::before) {
  background: rgb(255 255 255 / 0.08);
}

/* Cartão do motorista: lista agrupada como os Contatos do iPhone. */
.hub-driver__head {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-width: 0;
}

.hub-driver__eyebrow {
  margin: 0;
  font-size: 0.6875rem;
  @apply text-n-slate-11;
}

.hub-driver__name {
  display: -webkit-box;
  margin: 0;
  overflow: hidden;
  font-size: 0.9375rem;
  font-weight: 600;
  line-height: 1.3;
  letter-spacing: -0.01em;
  overflow-wrap: anywhere;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
  @apply text-n-slate-12;
}

.hub-driver__blocked {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  margin: 0;
  padding: 0.5rem 0.65rem;
  border-radius: 0.625rem;
  font-size: 0.75rem;
  font-weight: 500;
  @apply text-n-ruby-11 bg-n-ruby-2;
}

.hub-driver__list {
  display: flex;
  flex-direction: column;
  margin: 0;
  padding: 0;
  overflow: hidden;
  list-style: none;
  border-radius: 0.75rem;
  @apply bg-n-solid-1;
  box-shadow:
    0 0 0 1px rgb(15 23 42 / 0.06),
    0 1px 2px rgb(15 23 42 / 0.05);
}

.hub-driver__list li {
  position: relative;
  display: flex;
  align-items: center;
  gap: 0.65rem;
  min-height: 3rem;
  padding: 0.45rem 0.6rem;
}

/* Separador com recuo, alinhado ao texto (não ao ícone). */
.hub-driver__list li + li::before {
  position: absolute;
  top: 0;
  right: 0;
  left: 2.85rem;
  height: 1px;
  content: '';
  background: rgb(15 23 42 / 0.07);
}

.hub-driver__tile {
  display: grid;
  flex: 0 0 auto;
  width: 1.625rem;
  height: 1.625rem;
  place-items: center;
  color: #fff;
  border-radius: 0.45rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.hub-driver__tile.is-green {
  background: linear-gradient(180deg, #4cc764, #2fa84a);
}

.hub-driver__tile.is-amber {
  background: linear-gradient(180deg, #f2b33d, #dd8f1c);
}

.hub-driver__tile.is-blue {
  background: linear-gradient(180deg, #4a9dfa, #1f74e0);
}

.hub-driver__tile.is-indigo {
  background: linear-gradient(180deg, #7b7bf0, #5552d6);
}

.hub-driver__tile.is-gray {
  background: linear-gradient(180deg, #a4abb6, #7f8794);
}

.hub-driver__text {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  min-width: 0;
}

.hub-driver__label {
  font-size: 0.6875rem;
  line-height: 1.2;
  @apply text-n-slate-10;
}

.hub-driver__value {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.35rem;
  min-width: 0;
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.35;
  @apply text-n-slate-12;
}

.hub-driver__value.is-empty {
  font-weight: 400;
  @apply text-n-slate-10;
}

.hub-driver__value.is-warn {
  @apply text-n-ruby-11;
}

.hub-driver__pill {
  padding: 0.05rem 0.45rem;
  border-radius: 999px;
  font-size: 0.6875rem;
  font-weight: 600;
}

.hub-driver__pill.is-ok {
  color: #1f7a3d;
  background: rgb(52 199 89 / 0.16);
}

.hub-driver__pill.is-warn {
  color: #9a5b00;
  background: rgb(255 159 10 / 0.18);
}

.hub-driver__pill.is-muted,
.hub-driver__pill.is-wait {
  @apply text-n-slate-11 bg-n-alpha-2;
}

.hub-driver__actions {
  display: flex;
  flex: 0 0 auto;
  gap: 0.3rem;
}

.hub-driver__btn {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  height: 1.625rem;
  padding: 0 0.55rem;
  border: 0;
  border-radius: 999px;
  font-size: 0.72rem;
  font-weight: 600;
  text-decoration: none;
  color: #1f6fd6;
  background: rgb(10 132 255 / 0.1);
  cursor: pointer;
  transition:
    background-color 160ms ease,
    transform 120ms ease;
}

.hub-driver__btn.is-icon {
  width: 1.625rem;
  justify-content: center;
  padding: 0;
}

.hub-driver__btn:hover {
  background: rgb(10 132 255 / 0.18);
}

.hub-driver__btn:active {
  transform: scale(0.96);
}

.hub-driver__btn:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

:global(.dark .hub-driver__list) {
  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.08);
}

:global(.dark .hub-driver__list li + li::before) {
  background: rgb(255 255 255 / 0.08);
}

:global(.dark .hub-driver__btn) {
  color: #6cb2ff;
  background: rgb(10 132 255 / 0.18);
}

:global(.dark .hub-driver__pill.is-ok) {
  color: #7be08f;
}

:global(.dark .hub-driver__pill.is-warn) {
  color: #ffc46b;
}

@media (prefers-reduced-motion: reduce) {
  .hub-driver__btn {
    transition: none;
  }
}
</style>

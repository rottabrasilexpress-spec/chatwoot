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
  hubDayLabel,
  hubDoc,
  hubDocUrl,
  hubTimeLabel,
  hubTone,
  openHub,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';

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
const canRemind = computed(() =>
  Boolean(doc.value.can_remind && doc.value.envelope_id)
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

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="title"
    :description="description"
    width="md"
    overflow-y-auto
    @confirm="goToHub"
  >
    <div class="flex min-w-0 flex-col gap-4">
      <HubRoute
        :freight="freight"
        size="sm"
        interactive
        :current-key="docKey"
        class="-ms-1.5"
        @select="docKey = $event"
      />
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
            </li>
          </ul>
          <p
            v-if="meta.length"
            class="m-0 mt-3 flex flex-wrap gap-x-4 gap-y-1 text-xs tabular-nums text-n-slate-11"
          >
            <span v-for="item in meta" :key="item">{{ item }}</span>
          </p>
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
          <div
            class="flex min-w-0 flex-wrap items-center justify-between gap-x-3 gap-y-2"
          >
            <div class="min-w-0">
              <p class="m-0 text-xs text-n-slate-11">
                {{ t('ROTTA_HUB.INVENTORY.LINKED.LABEL') }}
              </p>
              <p class="m-0 truncate text-sm font-medium text-n-slate-12">
                {{ linkedDriver.name }}
              </p>
              <p
                v-if="linkedPlate"
                class="m-0 truncate text-xs tabular-nums text-n-slate-11"
              >
                {{ linkedPlate }}
              </p>
            </div>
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
                t('ROTTA_HUB.INVENTORY.LINKED.ASK', { name: linkedDriver.name })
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
        <p v-else class="m-0 text-sm text-n-slate-11">
          {{ t('ROTTA_HUB.INVENTORY.LINKED.NONE') }}
        </p>
      </section>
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

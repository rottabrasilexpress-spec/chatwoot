<script setup>
import { useI18n } from 'vue-i18n';
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import api from 'dashboard/api/rottaPickups';
import { pickupDateLabel, splitPickupName } from 'dashboard/helper/rottaPickup';
import {
  pickupRequest,
  pickupRevision,
} from 'dashboard/composables/useRottaPickupDialog';

const { t } = useI18n();

const route = useRoute();
const dialog = ref(null);
const reminders = ref([]);
const date = ref('');
const acknowledging = ref(false);
const error = ref(false);
const accountId = computed(() => route.params.accountId);
let inFlight = false;
let loadedAt = 0;
// Coming back to the tab fires focus and visibility, many times an hour.
const RETURN_FRESH_MS = 15 * 1000;
let timer;

const readReminders = async () => {
  if (document.hidden || inFlight || acknowledging.value || !accountId.value)
    return;
  inFlight = true;
  const account = accountId.value;
  try {
    const { data } = await api.reminders();
    if (account !== accountId.value) return;
    loadedAt = Date.now();
    date.value = data.day;
    reminders.value = data.items;
  } catch {
    // The next visible poll retries; keep the alert already on screen.
  } finally {
    inFlight = false;
  }
};

watch(
  [reminders, pickupRequest],
  () => {
    if (reminders.value.length && !pickupRequest.value && !dialog.value?.open) {
      dialog.value?.showModal();
    } else if (!reminders.value.length || pickupRequest.value) {
      dialog.value?.close();
    }
  },
  { flush: 'post' }
);

const onReturn = () => {
  if (Date.now() - loadedAt >= RETURN_FRESH_MS) readReminders();
};

watch(accountId, () => {
  reminders.value = [];
  readReminders();
});

watch(pickupRevision, readReminders);
onMounted(() => {
  readReminders();
  document.addEventListener('visibilitychange', onReturn);
  window.addEventListener('focus', onReturn);
  timer = window.setInterval(readReminders, 120000);
});

onUnmounted(() => {
  document.removeEventListener('visibilitychange', onReturn);
  window.removeEventListener('focus', onReturn);
  window.clearInterval(timer);
});

const acknowledge = async () => {
  if (acknowledging.value) return;
  acknowledging.value = true;
  error.value = false;
  try {
    await api.acknowledge(date.value, reminders.value);
    reminders.value = [];
  } catch {
    error.value = true;
  } finally {
    acknowledging.value = false;
  }
};

const timing = ({ days_until: days, reminder_kind: kind }) =>
  [
    kind === 'delivery'
      ? t('ROTTA_PICKUP.DELIVERY_TODAY')
      : t('ROTTA_PICKUP.TODAY'),
    t('ROTTA_PICKUP.ONE_DAY'),
    t('ROTTA_PICKUP.TWO_DAYS'),
  ][days];
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialog"
      aria-labelledby="pickup-reminder-title"
      class="rotta-mac-alert m-auto w-[calc(100%-2rem)] max-w-[25rem] text-n-slate-12"
      @cancel.prevent
    >
      <div class="px-5 pb-5 pt-6">
        <div class="flex flex-col items-center text-center">
          <span class="rotta-mac-alert__icon">
            <Icon icon="i-lucide-bell-ring" class="size-6" />
          </span>
          <h2
            id="pickup-reminder-title"
            class="mt-3 text-[15px] font-semibold tracking-[-0.01em]"
          >
            {{ $t('ROTTA_PICKUP.REMINDER') }}
          </h2>
          <p class="mt-1 text-[13px] leading-snug text-n-slate-11">
            {{ $t('ROTTA_PICKUP.REMINDER_DESCRIPTION') }}
          </p>
        </div>
        <ul
          v-if="reminders.length"
          class="rotta-mac-alert__list mt-4 max-h-[45vh] overflow-auto"
        >
          <li
            v-for="item in reminders"
            :key="item.id + '-' + (item.reminder_kind || 'pickup')"
            class="rotta-mac-alert__row"
            :class="
              item.reminder_kind === 'delivery' ? 'is-delivery' : 'is-pickup'
            "
          >
            <span class="rotta-mac-alert__glyph" aria-hidden="true">
              <Icon
                :icon="
                  item.reminder_kind === 'delivery'
                    ? 'i-lucide-package-check'
                    : 'i-lucide-truck'
                "
                class="size-4"
              />
            </span>
            <div class="min-w-0 flex-1">
              <p class="truncate text-[13px] font-semibold">
                {{ splitPickupName(item.name, item.date_label)[0] }}
              </p>
              <p class="text-xs tabular-nums text-n-slate-11">
                {{
                  item.reminder_kind === 'delivery'
                    ? $t('ROTTA_PICKUP.DELIVERY_DATE')
                    : $t('ROTTA_PICKUP.DATE')
                }}
                {{ '·' }}
                {{
                  item.reminder_kind === 'delivery'
                    ? pickupDateLabel(item.reminder_on)
                    : pickupDateLabel(item.starts_on, item.ends_on)
                }}
              </p>
              <p
                v-if="item.note"
                class="mt-0.5 break-words text-xs text-n-slate-11"
              >
                {{ item.note }}
              </p>
            </div>
            <span class="rotta-mac-alert__when">{{ timing(item) }}</span>
          </li>
        </ul>
        <p
          v-if="error"
          role="alert"
          class="mt-3 text-center text-[13px] text-n-ruby-11"
        >
          {{ $t('ROTTA_PICKUP.ACK_ERROR') }}
        </p>
        <button
          type="button"
          :disabled="acknowledging"
          class="rotta-mac-alert__button mt-5"
          @click="acknowledge"
        >
          {{
            acknowledging ? $t('ROTTA_PICKUP.ACKING') : $t('ROTTA_PICKUP.OK')
          }}
        </button>
      </div>
    </dialog>
  </Teleport>
</template>

<style scoped>
/* Alerta no padrão do macOS 26: vidro, ícone no topo, lista agrupada e
   botão em cápsula. Coleta em verde e entrega em vermelho, como na rota. */
.rotta-mac-alert {
  border: 0;
  border-radius: 26px;
  padding: 0;
  background: var(--mac-glass-strong, rgb(var(--solid-1)));
  backdrop-filter: blur(30px) saturate(160%);
  -webkit-backdrop-filter: blur(30px) saturate(160%);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.5),
    0 0 0 0.5px rgb(0 0 0 / 0.12),
    0 24px 60px rgb(0 0 0 / 0.22);
}

.rotta-mac-alert[open] {
  animation: rotta-alert-in 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-mac-alert::backdrop {
  background: rgb(0 0 0 / 0.28);
  backdrop-filter: blur(2px);
}

.rotta-mac-alert__icon {
  display: grid;
  place-items: center;
  width: 3.25rem;
  height: 3.25rem;
  border-radius: 14px;
  color: #fff;
  background: rgb(var(--brand));
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.rotta-mac-alert__list {
  border-radius: 14px;
  background: rgb(255 255 255 / 0.65);
  box-shadow: 0 0 0 0.5px rgb(0 0 0 / 0.08);
}

.rotta-mac-alert__row {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  padding: 0.6rem 0.75rem;
}

.rotta-mac-alert__row + .rotta-mac-alert__row {
  box-shadow: inset 0 0.5px 0 rgb(0 0 0 / 0.08);
}

.rotta-mac-alert__glyph {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 999px;
  color: #fff;
}

.is-pickup .rotta-mac-alert__glyph {
  background: #3f8a5a;
}

.is-delivery .rotta-mac-alert__glyph {
  background: #b5473d;
}

.rotta-mac-alert__when {
  flex-shrink: 0;
  border-radius: 999px;
  padding: 0.15rem 0.55rem;
  font-size: 0.6875rem;
  font-weight: 600;
  white-space: nowrap;
}

.is-pickup .rotta-mac-alert__when {
  color: #2f6b45;
  background: rgb(63 138 90 / 0.13);
}

.is-delivery .rotta-mac-alert__when {
  color: #94372f;
  background: rgb(181 71 61 / 0.12);
}

.rotta-mac-alert__button {
  display: block;
  width: 100%;
  height: 2.25rem;
  border-radius: 999px;
  color: #fff;
  font-size: 13px;
  font-weight: 600;
  background: rgb(var(--brand));
  transition: filter 120ms ease;
}

.rotta-mac-alert__button:active {
  filter: brightness(0.9);
}

.rotta-mac-alert__button:disabled {
  opacity: 0.5;
}

.rotta-mac-alert__button:focus-visible {
  outline: 3px solid var(--mac-focus, rgb(var(--brand) / 0.4));
  outline-offset: 2px;
}

.dark .rotta-mac-alert {
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.08),
    0 0 0 0.5px rgb(255 255 255 / 0.1),
    0 24px 60px rgb(0 0 0 / 0.5);
}

.dark .rotta-mac-alert__list {
  background: rgb(255 255 255 / 0.06);
  box-shadow: 0 0 0 0.5px rgb(255 255 255 / 0.08);
}

.dark .rotta-mac-alert__row + .rotta-mac-alert__row {
  box-shadow: inset 0 0.5px 0 rgb(255 255 255 / 0.08);
}

.dark .is-pickup .rotta-mac-alert__when {
  color: #8fd3a6;
  background: rgb(63 138 90 / 0.25);
}

.dark .is-delivery .rotta-mac-alert__when {
  color: #f0a69d;
  background: rgb(181 71 61 / 0.25);
}

@keyframes rotta-alert-in {
  from {
    opacity: 0;
    transform: scale(0.96);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-mac-alert[open] {
    animation: none;
  }
}
</style>

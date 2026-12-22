<!-- eslint-disable @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable @intlify/vue-i18n/no-raw-text */
import { computed, ref, toRef, watch, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import ContactPhotoViewer from 'dashboard/components-next/Contacts/ContactPhotoViewer.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useDriverPhoto } from 'dashboard/composables/useDriverPhoto';
import { hubDayLabel } from 'dashboard/helper/rottaHubTrail';
import { formatLocalPhone, localPhone } from 'dashboard/helper/rottaPhone';

// The driver linked to a freight: who it is, how to reach them, ANTT, vehicle
// and CNH, and "Desvincular" with its confirmation.
const props = defineProps({
  contactId: { type: Number, default: null },
  freightId: { type: String, default: '' },
  // { driver, files } from the hub, null before the first answer.
  linked: { type: Object, default: null },
  phone: { type: String, default: '' },
  loading: { type: Boolean, default: false },
});
const emit = defineEmits(['unlinked', 'register', 'asking']);

const { t } = useI18n();
const unlinkAsk = ref(false);
const unlinking = ref(false);
const unlinkedName = ref('');
const viewing = ref(false);
const photo = useDriverPhoto(toRef(props, 'phone'));

const linkedDriver = computed(() => props.linked?.driver || null);
const linkedPlate = computed(() =>
  [linkedDriver.value?.plate, linkedDriver.value?.model]
    .filter(Boolean)
    .join(' · ')
);

const driverPhone = computed(() => formatLocalPhone(props.phone));
const driverWhatsapp = computed(() => {
  const digits = localPhone(props.phone);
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
const driverFiles = computed(() => Number(props.linked?.files || 0));

const unlink = async () => {
  if (unlinking.value || !linkedDriver.value) return;
  const { name } = linkedDriver.value;
  unlinking.value = true;
  try {
    await RottaHubAPI.unlinkFreightDriver(props.contactId, props.freightId);
    unlinkAsk.value = false;
    unlinkedName.value = name || t('ROTTA_HUB.DIALOG.DRIVER_FALLBACK');
    emit('unlinked');
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('ROTTA_HUB.INVENTORY.LINKED.ERROR')
    );
  } finally {
    unlinking.value = false;
  }
};

const askRef = ref(null);
// The question opens at the end of the card, often below what is on screen.
watch(unlinkAsk, async value => {
  emit('asking', value);
  if (!value) return;
  await nextTick();
  askRef.value?.scrollIntoView?.({ block: 'nearest', behavior: 'smooth' });
});
const reset = () => {
  unlinkAsk.value = false;
  viewing.value = false;
};
watch(
  () => props.freightId,
  () => {
    reset();
    unlinkedName.value = '';
  }
);
watch(
  () => linkedDriver.value?.name,
  name => {
    reset();
    if (name) unlinkedName.value = '';
  }
);
</script>

<template>
  <section class="hub-panel" :aria-busy="loading || unlinking">
    <p v-if="loading" class="m-0 text-sm text-n-slate-11">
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
        @click="emit('register')"
      />
    </template>
    <template v-else-if="linkedDriver">
      <div class="hub-driver__head">
        <button
          v-if="photo"
          type="button"
          class="hub-driver__photo"
          :aria-label="`Ampliar a foto de ${linkedDriver.name}`"
          @click="viewing = true"
        >
          <img :src="photo" alt="" />
        </button>
        <span v-else class="hub-driver__photo" aria-hidden="true">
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
      <p v-if="linkedDriver.blocked" class="hub-driver__blocked" role="alert">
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
            <span v-if="driverPhone" class="hub-driver__value tabular-nums">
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
                  copiedKey === 'phone' ? 'i-lucide-check' : 'i-lucide-copy'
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
            <span v-if="driverRntrc" class="hub-driver__value tabular-nums">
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
                  copiedKey === 'antt' ? 'i-lucide-check' : 'i-lucide-copy'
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
                  copiedKey === 'plate' ? 'i-lucide-check' : 'i-lucide-copy'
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
            <span class="hub-driver__value" :class="{ 'is-warn': cnhExpired }">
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
        ref="askRef"
        role="alertdialog"
        aria-labelledby="hub-unlink-ask"
        aria-describedby="hub-unlink-detail"
        class="hub-ask"
      >
        <p id="hub-unlink-ask" class="hub-ask__title">
          {{
            t('ROTTA_HUB.INVENTORY.LINKED.ASK', {
              name: linkedDriver.name,
            })
          }}
        </p>
        <p id="hub-unlink-detail" class="hub-ask__detail">
          {{ t('ROTTA_HUB.INVENTORY.LINKED.ASK_DETAIL') }}
          {{ t('ROTTA_HUB.DIALOG.DRIVER_SENT_NOTE') }}
        </p>
        <div class="hub-ask__actions">
          <button
            type="button"
            class="fin-btn"
            :disabled="unlinking"
            @click="unlinkAsk = false"
          >
            {{ t('ROTTA_HUB.INVENTORY.LINKED.CANCEL') }}
          </button>
          <button
            type="button"
            class="fin-btn hub-ask__confirm"
            :disabled="unlinking"
            @click="unlink"
          >
            <span
              v-if="unlinking"
              class="i-lucide-loader-circle size-4 animate-spin"
              aria-hidden="true"
            />
            {{ t('ROTTA_HUB.INVENTORY.LINKED.CONFIRM') }}
          </button>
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
        @click="emit('register')"
      />
    </template>
    <ContactPhotoViewer
      v-if="viewing && photo"
      :preview="photo"
      :full="photo"
      :name="linkedDriver?.name || ''"
      :phone="phone"
      @close="viewing = false"
    />
  </section>
</template>

<style scoped>
/* The driver's side of the freight, on the same card as the document. */
.hub-ask {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  padding: 0.875rem;
  background: var(--f-brick-soft);
  border-radius: 0.875rem;
  scroll-margin: 1rem;
}

.hub-ask p {
  margin: 0;
}

.hub-ask__title {
  font-size: 0.875rem;
  font-weight: 650;
  color: var(--f-brick);
}

.hub-ask__detail {
  font-size: 0.75rem;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.hub-ask__actions {
  display: flex;
  gap: 0.5rem;
  justify-content: flex-end;
  margin-top: 0.375rem;
}

.rotta-fin .hub-ask__actions .hub-ask__confirm {
  color: #fff;
  background: linear-gradient(180deg, #b5564c, #97423a);
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.2);
}

.hub-panel {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  min-width: 0;
  padding: 1rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

/* Their WhatsApp photo; the initials when there is none to show. */
.hub-driver__photo {
  display: grid;
  flex: 0 0 auto;
  width: 3.5rem;
  height: 3.5rem;
  padding: 0;
  overflow: hidden;
  place-items: center;
  font-size: 1.125rem;
  font-weight: 600;
  letter-spacing: 0.02em;
  color: #fff;
  background: linear-gradient(180deg, #a59786, #857767);
  border: 0;
  border-radius: 999px;
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.3),
    0 1px 3px rgb(60 45 30 / 0.2);
}

.hub-driver__photo img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  animation: hub-photo 260ms ease-out;
}

@keyframes hub-photo {
  from {
    opacity: 0;
  }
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
  background: var(--f-field);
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
  background: var(--f-line);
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
  color: var(--f-ink-2);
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
  color: #1a6b35;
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
  min-height: 1.75rem;
  padding: 0 0.65rem;
  border: 0;
  border-radius: 999px;
  font-size: 0.72rem;
  font-weight: 600;
  text-decoration: none;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  cursor: pointer;
  transition:
    filter 160ms ease,
    transform 120ms ease;
}

.hub-driver__btn.is-icon {
  width: 1.75rem;
  justify-content: center;
  padding: 0;
}

.hub-driver__btn:hover {
  filter: brightness(0.95);
}

.hub-driver__btn:active {
  transform: scale(0.96);
}

.hub-driver__btn:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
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

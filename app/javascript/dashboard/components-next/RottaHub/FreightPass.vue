<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Avatar from 'next/avatar/Avatar.vue';
import GoogleMapsButton from 'dashboard/components-next/RottaMap/GoogleMapsButton.vue';
import DriverValueEdit from '../RottaDriverValue/DriverValueEdit.vue';
import {
  canChangeDriverValue,
  driverValueOf,
} from 'dashboard/helper/rottaDriverValue';
import { formatBRL } from 'dashboard/helper/rottaPayments';
import { formatHubPhone, freightProfile } from 'dashboard/helper/rottaHubTrail';
import {
  PICKUP_SUFFIX_KEY,
  splitPickupName,
} from 'dashboard/helper/rottaPickup';
import { shortPlace } from 'dashboard/helper/rottaRoute';
import { routeFromProfile } from 'dashboard/helper/rottaRouteMap';
import {
  daysBetween,
  freightMoment,
  longDay,
} from 'dashboard/helper/freightPass';

// The freight as a travel pass, like the boarding passes in Apple Wallet:
// who is moving, from where to where, on which days, and below the
// perforation what only the team needs.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  freight: { type: Object, required: true },
  closed: { type: Boolean, default: false },
  // The move in the calendar, when it is this freight: people agree on other
  // days by message, and the contract stays as it was signed.
  move: { type: Object, default: null },
});
const dates = computed(() =>
  props.move
    ? {
        ...props.freight,
        collection_date: props.move.starts_on,
        delivery_date: props.move.delivery_on || props.freight.delivery_date,
      }
    : props.freight
);
const done = computed(() => props.move?.done || {});

const attributes = computed(() => props.contact?.custom_attributes || {});
const profile = computed(() => freightProfile(props.contact, props.freight.id));
const name = computed(
  () =>
    splitPickupName(
      props.contact?.name,
      attributes.value[PICKUP_SUFFIX_KEY],
      true
    )[0] || 'Cliente'
);
const phone = computed(() => formatHubPhone(props.contact?.phone_number));
const mapRoute = computed(() => routeFromProfile(profile.value));

const place = value => shortPlace(value || '').trim();
const stops = computed(() => [
  {
    key: 'from',
    label: done.value.pickup ? 'Coletado' : 'Coleta',
    place: place(profile.value.origin),
    day: longDay(dates.value.collection_date),
  },
  {
    key: 'to',
    label: done.value.delivery ? 'Entregue' : 'Entrega',
    place: place(profile.value.destination),
    day: longDay(dates.value.delivery_date),
  },
]);
const span = computed(() => {
  const days = daysBetween(
    dates.value.collection_date,
    dates.value.delivery_date
  );
  if (days === null || days < 0) return '';
  if (days === 0) return 'mesmo dia';
  return days === 1 ? '1 dia' : `${days} dias`;
});
const moment = computed(() =>
  freightMoment(dates.value, new Date(), done.value)
);

const facts = computed(() => {
  const total = props.freight.payments?.total;
  // Without a value it is asked for, while the move is still going on.
  const driver =
    driverValueOf(props.contact, props.freight.id) ||
    (props.closed &&
      props.freight.status === 'active' &&
      canChangeDriverValue(props.contact, props.freight.id));
  return [
    total && { key: 'total', label: 'Valor do frete', value: formatBRL(total) },
    driver && {
      key: 'driver',
      label: 'Valor do motorista',
      team: true,
    },
  ].filter(Boolean);
});

const copied = ref(false);
let timer = null;
const copyCode = async () => {
  try {
    await copyTextToClipboard(props.freight.code);
    copied.value = true;
    clearTimeout(timer);
    timer = setTimeout(() => {
      copied.value = false;
    }, 1800);
  } catch (error) {
    useAlert('Não foi possível copiar.');
  }
};
onBeforeUnmount(() => clearTimeout(timer));
</script>

<template>
  <section class="pass" aria-label="Frete">
    <header class="pass__who">
      <Avatar :name="name" :src="contact.thumbnail" :size="44" rounded-full />
      <div class="min-w-0 flex-1">
        <h3>{{ name }}</h3>
        <p v-if="phone">{{ phone }}</p>
      </div>
      <span v-if="moment" class="pass__moment" :class="`is-${moment.tone}`">
        {{ moment.text }}
      </span>
    </header>

    <div class="pass__route">
      <template v-for="(stop, index) in stops" :key="stop.key">
        <div v-if="index" class="pass__line" aria-hidden="true">
          <span class="pass__track">
            <span class="pass__truck">
              <span class="i-lucide-truck size-4" />
            </span>
          </span>
          <small v-if="span">{{ span }}</small>
        </div>
        <div class="pass__stop" :class="`is-${stop.key}`">
          <small>{{ stop.label }}</small>
          <strong :class="{ 'is-empty': !stop.place }">
            {{ stop.place || 'Cidade não informada' }}
          </strong>
          <span>{{ stop.day || 'Sem data' }}</span>
        </div>
      </template>
    </div>

    <div class="pass__cut" aria-hidden="true" />

    <div class="pass__facts">
      <dl>
        <div v-if="freight.code">
          <dt>Frete</dt>
          <dd>
            <button
              type="button"
              class="pass__code"
              :aria-label="`Copiar o código ${freight.code}`"
              @click="copyCode"
            >
              {{ copied ? 'Copiado' : freight.code }}
              <span
                class="size-3.5"
                :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
                aria-hidden="true"
              />
            </button>
          </dd>
        </div>
        <div v-for="fact in facts" :key="fact.key" :class="`is-${fact.key}`">
          <dt>
            {{ fact.label }}
            <span
              v-if="fact.team"
              class="i-lucide-lock size-3"
              title="Só a equipe vê"
              role="img"
              aria-label="Só a equipe vê"
            />
          </dt>
          <dd>
            <DriverValueEdit
              v-if="fact.key === 'driver'"
              :contact="contact"
              :freight-id="freight.id"
            />
            <template v-else>{{ fact.value }}</template>
          </dd>
        </div>
      </dl>
      <GoogleMapsButton
        v-if="mapRoute.origin || mapRoute.destination"
        label="Ver rota"
        :origin="mapRoute.origin"
        :destination="mapRoute.destination"
        :title="contact.name"
      />
    </div>
  </section>
</template>

<style scoped>
.pass {
  --p-from: #2f7a5c;
  --p-to: #b4493f;

  container-type: inline-size;
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 2px rgb(60 45 30 / 0.05),
    0 10px 24px -14px rgb(60 45 30 / 0.28);
}

:global(.dark .pass) {
  --p-from: #86cfab;
  --p-to: #eb9a90;
}

.pass__who {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  padding: 1rem 1.125rem 0;
}

.pass__who h3 {
  display: -webkit-box;
  margin: 0;
  overflow: hidden;
  font-size: 1rem;
  font-weight: 650;
  line-height: 1.25;
  letter-spacing: -0.01em;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.pass__who p {
  margin: 0.0625rem 0 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.pass__moment {
  flex: 0 0 auto;
  align-self: flex-start;
  padding: 0.3125rem 0.6875rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
  white-space: nowrap;
  background: var(--f-field);
  border-radius: 999px;
}

.pass__moment.is-now {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
}

.pass__moment.is-soon {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

.pass__moment.is-done {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.pass__route {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(5rem, 0.8fr) minmax(0, 1fr);
  gap: 1rem;
  align-items: center;
  padding: 1rem 1.125rem 1.125rem;
}

.pass__stop {
  min-width: 0;
}

.pass__stop.is-to {
  text-align: end;
}

.pass__stop small {
  display: block;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--p-from);
}

.pass__stop.is-to small {
  color: var(--p-to);
}

.pass__stop strong {
  display: block;
  font-size: 1.5rem;
  font-weight: 700;
  line-height: 1.15;
  letter-spacing: -0.022em;
  text-wrap: balance;
}

.pass__stop strong.is-empty {
  font-size: 1rem;
  font-weight: 500;
  color: var(--f-ink-3);
}

.pass__stop > span {
  display: block;
  margin-top: 0.1875rem;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.pass__line {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  align-items: center;
}

.pass__track {
  position: relative;
  display: grid;
  place-items: center;
  width: 100%;
  height: 2rem;
}

.pass__track::before {
  position: absolute;
  inset-inline: 0;
  top: calc(50% - 1px);
  height: 2px;
  content: '';
  background: linear-gradient(90deg, var(--p-from), var(--p-to));
  border-radius: 999px;
  opacity: 0.55;
}

.pass__truck {
  position: relative;
  display: grid;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: var(--f-ink);
  background: var(--f-card);
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(60 45 30 / 0.16);
}

.pass__line small {
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

/* The perforation: two bites on the sides and a dashed line between them. */
.pass__cut {
  position: relative;
  height: 0;
  margin: 0 1rem;
  border-top: 1.5px dashed var(--f-line);
}

.pass__cut::before,
.pass__cut::after {
  position: absolute;
  top: calc(-0.5rem - 1px);
  width: 1rem;
  height: 1rem;
  content: '';
  background: var(--f-paper);
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.pass__cut::before {
  left: -1.5rem;
  clip-path: inset(-1px -1px -1px 50%);
}

.pass__cut::after {
  right: -1.5rem;
  clip-path: inset(-1px 50% -1px -1px);
}

.pass__facts {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem 1.5rem;
  align-items: center;
  justify-content: space-between;
  padding: 0.875rem 1.125rem;
}

.pass__facts dl {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem 2rem;
  margin: 0;
}

.pass__facts dt {
  display: flex;
  gap: 0.25rem;
  align-items: center;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.pass__facts dd {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 600;
  letter-spacing: -0.005em;
}

.pass__code {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  padding: 0;
  font: inherit;
  color: inherit;
  background: transparent;
  border: 0;
  border-radius: 0.375rem;
}

.pass__code > span {
  color: var(--f-ink-3);
}

.pass__code:hover > span {
  color: var(--f-accent);
}

@container (max-width: 30rem) {
  .pass__who,
  .pass__route,
  .pass__facts {
    padding-inline: 0.875rem;
  }

  .pass__route {
    grid-template-columns: minmax(0, 1fr) 3.25rem minmax(0, 1fr);
    gap: 0.5rem;
  }

  .pass__stop strong {
    font-size: 1.125rem;
  }

  .pass__facts {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    justify-items: start;
  }

  .pass__facts dl {
    display: contents;
  }

  /* Room for the field, the buttons and the group's new name. */
  .pass__facts .is-driver {
    grid-column: 1 / -1;
    width: 100%;
  }
}
</style>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { decodeGooglePolyline } from 'dashboard/routes/dashboard/settings/calculator/googleMapHelpers';
import {
  cleanAddress,
  embedLink,
  formatDriveTime,
  formatKm,
  mapAuthState,
} from 'dashboard/helper/rottaRouteMap';

// A route between two addresses (or one place) on Google Maps. The line,
// distance and time come from the server (Google Routes, by car, no tolls);
// the interactive map needs the browser key, and without it the page falls
// back to Google's keyless embedded map.
const props = defineProps({
  origin: { type: String, default: '' },
  destination: { type: String, default: '' },
  compact: { type: Boolean, default: false },
});

const COLLECT = '#2f8f5b';
const DELIVER = '#c2413b';
const LINE = '#b5653f';

const mapEl = ref(null);
const route = ref(null);
const loading = ref(false);
const error = ref('');
const mapFailed = ref(false);
let map = null;
let overlays = [];
let request = 0;
let resizeObserver = null;

const apiKey = computed(() => {
  const config = window.chatwootConfig || {};
  return (
    config.rottaGoogleMapsApiKey ||
    document.querySelector('meta[name="rotta-google-maps-api-key"]')?.content ||
    ''
  );
});
// Shared by every map window: the key either works on this site or not.
const mapAuthFailed = mapAuthState;
const hasBoth = computed(() => Boolean(props.origin && props.destination));
const useLiveMap = computed(
  () =>
    Boolean(apiKey.value) &&
    hasBoth.value &&
    !mapFailed.value &&
    !mapAuthFailed.value &&
    // eslint-disable-next-line no-use-before-define
    !error.value
);
// Google's keyless map misreads long addresses ("334. Vila ... Cep: ...")
// and falls back to the world map: once the route is known, use its exact
// start and end points instead of the text.
const routeEnds = computed(() => {
  const path = decodeGooglePolyline(route.value?.polyline || '');
  if (!path.length) return null;
  const at = point => `${point.lat.toFixed(6)},${point.lng.toFixed(6)}`;
  return { from: at(path[0]), to: at(path[path.length - 1]) };
});
const embedSrc = computed(() =>
  routeEnds.value
    ? embedLink(routeEnds.value.from, routeEnds.value.to)
    : embedLink(cleanAddress(props.origin), cleanAddress(props.destination))
);
const distance = computed(() => formatKm(route.value?.distance_km));
const driveTime = computed(() =>
  formatDriveTime(route.value?.duration_minutes)
);
// Street View: the yellow pegman on the live map, plus one-click buttons to
// see the street at the pickup (A) and the delivery (B). Without the browser
// key the buttons open Google Maps' own Street View in a new tab.
const endpoints = computed(() => {
  const path = decodeGooglePolyline(route.value?.polyline || '');
  if (!path.length) return null;
  return { A: path[0], B: path[path.length - 1] };
});
const streetView = ref(false);
// Keyless Street View inside the window (no trip out to Google Maps).
const panoEmbed = ref('');
const panoSrc = point =>
  `https://maps.google.com/maps?layer=c&cbll=${point.lat},${point.lng}&cbp=11,0,0,0,0&hl=pt-BR&output=svembed`;
const showStreet = which => {
  const point = endpoints.value?.[which];
  if (!point) return;
  if (map && window.google?.maps) {
    const pano = map.getStreetView();
    pano.setPosition(point);
    pano.setPov({ heading: 0, pitch: 0 });
    pano.setVisible(true);
    return;
  }
  panoEmbed.value = panoSrc(point);
  streetView.value = true;
};
const leaveStreet = () => {
  panoEmbed.value = '';
  streetView.value = false;
  map?.getStreetView()?.setVisible(false);
};

let mapsPromise = null;
const loadGoogleMaps = () => {
  if (window.google?.maps?.Map) return Promise.resolve(window.google.maps);
  if (mapsPromise) return mapsPromise;
  mapsPromise = new Promise((resolve, reject) => {
    const done = () =>
      window.google?.maps?.Map
        ? resolve(window.google.maps)
        : reject(new Error('maps'));
    const existing = document.querySelector('script[data-rotta-google-maps]');
    if (existing) {
      if (window.google?.maps?.Map) done();
      else {
        existing.addEventListener('load', () => setTimeout(done, 50));
        existing.addEventListener('error', () => reject(new Error('maps')));
      }
      return;
    }
    // A key that refuses this site (RefererNotAllowedMapError) loads fine
    // and then paints "Ops! Algo deu errado": fall back to the keyless map.
    const previousAuthFailure = window.gm_authFailure;
    window.gm_authFailure = () => {
      mapAuthFailed.value = true;
      if (typeof previousAuthFailure === 'function') previousAuthFailure();
    };
    const callback = '__rottaRouteMapReady';
    window[callback] = () => {
      delete window[callback];
      done();
    };
    const script = document.createElement('script');
    script.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(
      apiKey.value
    )}&libraries=geometry&language=pt-BR&region=BR&loading=async&callback=${callback}`;
    script.async = true;
    script.dataset.rottaGoogleMaps = 'true';
    script.onerror = () => {
      mapsPromise = null;
      reject(new Error('maps'));
    };
    document.head.appendChild(script);
  }).catch(err => {
    mapsPromise = null;
    throw err;
  });
  return mapsPromise;
};

const clearOverlays = () => {
  overlays.forEach(item => item.setMap(null));
  overlays = [];
};

const pin = (maps, position, label, color, title) =>
  new maps.Marker({
    position,
    map,
    title,
    label: { text: label, color: '#ffffff', fontWeight: '700' },
    icon: {
      path: maps.SymbolPath.CIRCLE,
      scale: 13,
      fillColor: color,
      fillOpacity: 1,
      strokeColor: '#ffffff',
      strokeWeight: 3,
    },
  });

const draw = async () => {
  if (!useLiveMap.value || !route.value?.polyline) return;
  try {
    const maps = await loadGoogleMaps();
    await nextTick();
    if (!mapEl.value) return;
    if (!map) {
      map = new maps.Map(mapEl.value, {
        center: { lat: -15.8, lng: -47.9 },
        zoom: 5,
        mapTypeControl: true,
        mapTypeControlOptions: {
          style: maps.MapTypeControlStyle.HORIZONTAL_BAR,
          position: maps.ControlPosition.TOP_LEFT,
          mapTypeIds: ['roadmap', 'hybrid'],
        },
        zoomControl: true,
        streetViewControl: true,
        streetViewControlOptions: {
          position: maps.ControlPosition.RIGHT_BOTTOM,
        },
        fullscreenControl: false,
        clickableIcons: false,
        gestureHandling: 'greedy',
      });
      const pano = map.getStreetView();
      pano.setOptions({
        addressControl: true,
        enableCloseButton: true,
        fullscreenControl: false,
        motionTracking: false,
      });
      pano.addListener('visible_changed', () => {
        streetView.value = pano.getVisible();
      });
    }
    clearOverlays();
    const path = decodeGooglePolyline(route.value.polyline);
    if (!path.length) return;
    overlays.push(
      new maps.Polyline({
        path,
        map,
        strokeColor: LINE,
        strokeOpacity: 0.95,
        strokeWeight: 5,
      })
    );
    overlays.push(pin(maps, path[0], 'A', COLLECT, props.origin));
    overlays.push(
      pin(maps, path[path.length - 1], 'B', DELIVER, props.destination)
    );
    const bounds = new maps.LatLngBounds();
    path.forEach(point => bounds.extend(point));
    map.fitBounds(bounds, 48);
  } catch (err) {
    mapFailed.value = true;
  }
};

const load = async () => {
  request += 1;
  const id = request;
  route.value = null;
  error.value = '';
  if (!hasBoth.value) return;
  loading.value = true;
  try {
    const { data } = await RottaHubAPI.route(props.origin, props.destination);
    if (id !== request) return;
    route.value = data;
    draw();
  } catch (err) {
    if (id !== request) return;
    error.value =
      err?.response?.data?.error || 'Não foi possível traçar essa rota agora.';
  } finally {
    if (id === request) loading.value = false;
  }
};

watch(() => [props.origin, props.destination], load, { immediate: true });

// "Recalcular rota": ask Google again from scratch (route, map, warnings).
const recalculating = computed(() => loading.value);
const recalculate = () => {
  if (!hasBoth.value || loading.value) return;
  mapFailed.value = false;
  leaveStreet();
  clearOverlays();
  map = null;
  load();
  // eslint-disable-next-line no-use-before-define
  loadInsights();
};

// Smart warnings (ferry, dirt road, no-parking or main street, truck rules),
// loaded after the route so the map never waits for them.
const insights = ref([]);
const insightsLoading = ref(false);
const insightsOpen = ref(true);
let insightsTicket = 0;
const loadInsights = async () => {
  insights.value = [];
  if (!props.origin || !props.destination) return;
  insightsTicket += 1;
  const ticket = insightsTicket;
  insightsLoading.value = true;
  try {
    // The server reads the map data in the background: ask again until ready.
    for (let attempt = 0; attempt < 30; attempt += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { data } = await RottaHubAPI.routeInsights(
        props.origin,
        props.destination
      );
      if (ticket !== insightsTicket) return;
      if (!data?.pending) {
        insights.value = data?.warnings || [];
        break;
      }
      // eslint-disable-next-line no-await-in-loop
      await new Promise(resolve => {
        setTimeout(resolve, 3000);
      });
      if (ticket !== insightsTicket) return;
    }
  } catch (insightsError) {
    if (ticket === insightsTicket) insights.value = [];
  } finally {
    if (ticket === insightsTicket) insightsLoading.value = false;
  }
};
watch(() => [props.origin, props.destination], loadInsights, {
  immediate: true,
});
const KIND_ICON = {
  ferry: 'i-lucide-ship',
  unpaved: 'i-lucide-mountain',
  parking: 'i-lucide-circle-parking-off',
  main_street: 'i-lucide-traffic-cone',
  truck_restriction: 'i-lucide-truck',
  access: 'i-lucide-triangle-alert',
  other: 'i-lucide-info',
};
const PLACE_LABEL = { coleta: 'Coleta', entrega: 'Entrega', rota: 'Rota' };
const alertCount = computed(
  () => insights.value.filter(item => item.level === 'alert').length
);

// The window can be resized or maximized: keep the route framed.
watch(mapEl, element => {
  resizeObserver?.disconnect();
  if (!element || typeof ResizeObserver === 'undefined') return;
  resizeObserver = new ResizeObserver(() => {
    if (!map || !window.google?.maps) return;
    window.google.maps.event.trigger(map, 'resize');
  });
  resizeObserver.observe(element);
});

onBeforeUnmount(() => {
  request += 1;
  resizeObserver?.disconnect();
  clearOverlays();
  map = null;
});
</script>

<template>
  <div class="rotta-route-map" :class="{ 'is-compact': compact }">
    <div class="rotta-route-map__places">
      <p v-if="origin" class="rotta-route-map__place">
        <span class="rotta-route-map__dot is-collect" aria-hidden="true">
          A
        </span>
        <span class="min-w-0">
          <span class="rotta-route-map__label">Coleta</span>
          <span class="rotta-route-map__address">{{ origin }}</span>
        </span>
      </p>
      <p v-if="destination" class="rotta-route-map__place">
        <span class="rotta-route-map__dot is-deliver" aria-hidden="true">
          B
        </span>
        <span class="min-w-0">
          <span class="rotta-route-map__label">Entrega</span>
          <span class="rotta-route-map__address">{{ destination }}</span>
        </span>
      </p>
    </div>

    <div class="rotta-route-map__bar">
      <div class="rotta-route-map__facts" aria-live="polite">
        <span v-if="loading" class="rotta-route-map__fact is-muted">
          <span class="i-lucide-loader-circle size-4 animate-spin" />
          Calculando a rota…
        </span>
        <template v-else-if="route">
          <span v-if="distance" class="rotta-route-map__fact">
            <span class="i-lucide-route size-4" aria-hidden="true" />
            {{ distance }}
          </span>
          <span v-if="driveTime" class="rotta-route-map__fact">
            <span class="i-lucide-clock-3 size-4" aria-hidden="true" />
            {{ driveTime }} de carro
          </span>
        </template>
        <span v-else-if="error" class="rotta-route-map__fact is-error">
          <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
          {{ error }}
        </span>
      </div>
      <div class="rotta-route-map__actions">
        <button
          v-if="hasBoth"
          type="button"
          class="rotta-route-map__button"
          :class="{ 'is-primary': error }"
          :disabled="recalculating"
          title="Calcular a rota de novo no Google Maps"
          @click="recalculate"
        >
          <span
            class="i-lucide-refresh-cw size-4"
            :class="{ 'animate-spin': recalculating }"
            aria-hidden="true"
          />
          Recalcular rota
        </button>
        <template v-if="endpoints">
          <button
            v-if="streetView"
            type="button"
            class="rotta-route-map__button"
            @click="leaveStreet"
          >
            <span class="i-lucide-map size-4" aria-hidden="true" />
            Voltar ao mapa
          </button>
          <template v-else>
            <button
              type="button"
              class="rotta-route-map__button"
              title="Ver a rua da coleta no Street View"
              @click="showStreet('A')"
            >
              <span class="rotta-route-map__pegman" aria-hidden="true" />
              Rua da coleta
            </button>
            <button
              type="button"
              class="rotta-route-map__button"
              title="Ver a rua da entrega no Street View"
              @click="showStreet('B')"
            >
              <span class="rotta-route-map__pegman" aria-hidden="true" />
              Rua da entrega
            </button>
          </template>
        </template>
      </div>
    </div>

    <section
      v-if="insightsLoading || insights.length"
      class="rotta-route-map__insights"
      aria-live="polite"
    >
      <button
        type="button"
        class="rotta-route-map__insights-head"
        :aria-expanded="insightsOpen"
        @click="insightsOpen = !insightsOpen"
      >
        <span class="i-lucide-shield-alert size-4" aria-hidden="true" />
        <span v-if="insightsLoading">Analisando a rota…</span>
        <span v-else>
          Avisos da rota ({{ insights.length }})
          <span v-if="alertCount" class="rotta-route-map__alert-count">
            {{ alertCount }} importante{{ alertCount > 1 ? 's' : '' }}
          </span>
        </span>
        <span
          class="ms-auto size-4"
          :class="
            insightsOpen ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
          "
          aria-hidden="true"
        />
      </button>
      <ul
        v-if="insightsOpen && insights.length"
        class="rotta-route-map__insight-list"
      >
        <li
          v-for="(item, index) in insights"
          :key="index"
          class="rotta-route-map__insight"
          :class="`is-${item.level}`"
        >
          <span
            class="rotta-route-map__insight-icon size-4"
            :class="KIND_ICON[item.kind] || KIND_ICON.other"
            aria-hidden="true"
          />
          <div class="min-w-0">
            <p class="rotta-route-map__insight-title">
              {{ item.title }}
              <span class="rotta-route-map__tag">{{
                PLACE_LABEL[item.place] || 'Rota'
              }}</span>
              <span class="rotta-route-map__tag is-sure">
                {{ item.source || 'Google Maps' }}
              </span>
            </p>
            <p v-if="item.detail" class="rotta-route-map__insight-detail">
              {{ item.detail }}
            </p>
          </div>
        </li>
      </ul>
      <p
        v-if="insightsOpen && insights.length"
        class="rotta-route-map__insight-note"
      >
        Dados do Google Maps e do OpenStreetMap. Um trecho sem aviso pode não
        estar mapeado: na dúvida, confirme com o cliente.
      </p>
    </section>

    <div class="rotta-route-map__canvas">
      <div v-if="useLiveMap" ref="mapEl" class="rotta-route-map__live" />
      <iframe
        v-else-if="panoEmbed"
        :key="panoEmbed"
        :src="panoEmbed"
        title="Street View"
        class="rotta-route-map__live"
      />
      <iframe
        v-else
        :key="embedSrc"
        :src="embedSrc"
        title="Mapa da rota no Google Maps"
        loading="lazy"
        referrerpolicy="no-referrer-when-downgrade"
        class="rotta-route-map__live"
      />
    </div>
  </div>
</template>

<style scoped>
.rotta-route-map {
  display: flex;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
  height: 100%;
  gap: 0.75rem;
}

.rotta-route-map__places {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(14rem, 1fr));
  gap: 0.5rem;
}

.rotta-route-map__place {
  display: flex;
  align-items: flex-start;
  gap: 0.625rem;
  min-width: 0;
  padding: 0.625rem 0.75rem;
  margin: 0;
  background: rgb(var(--solid-1));
  border-radius: 0.875rem;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-route-map__dot {
  display: grid;
  flex: 0 0 auto;
  width: 1.5rem;
  height: 1.5rem;
  place-items: center;
  font-size: 0.75rem;
  font-weight: 700;
  color: #fff;
  border-radius: 999px;
}

.rotta-route-map__dot.is-collect {
  background: #2f8f5b;
}

.rotta-route-map__dot.is-deliver {
  background: #c2413b;
}

.rotta-route-map__label {
  display: block;
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.rotta-route-map__address {
  display: block;
  overflow: hidden;
  font-size: 0.875rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-route-map__bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.rotta-route-map__facts,
.rotta-route-map__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}

.rotta-route-map__fact {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  height: 2rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
  font-variant-numeric: tabular-nums;
}

.rotta-route-map__fact.is-muted {
  font-weight: 500;
  color: rgb(var(--slate-11));
}

.rotta-route-map__fact.is-error {
  font-weight: 500;
  color: rgb(var(--ruby-11));
}

.rotta-route-map__button {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  height: 2rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.12);
  transition: background-color 150ms ease;
}

.rotta-route-map__button:hover {
  background: rgb(var(--slate-3));
}

.rotta-route-map__insights {
  flex: 0 0 auto;
  border-radius: 0.875rem;
  background: rgb(var(--solid-1));
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-route-map__insights-head {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  width: 100%;
  padding: 0.5rem 0.75rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  text-align: start;
}

.rotta-route-map__alert-count {
  margin-inline-start: 0.375rem;
  padding: 0.0625rem 0.5rem;
  font-size: 0.6875rem;
  color: #fff;
  background: #c2413b;
  border-radius: 999px;
}

.rotta-route-map__insight-list {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(17rem, 1fr));
  gap: 0.5rem;
  max-height: 11rem;
  padding: 0 0.75rem 0.75rem;
  margin: 0;
  overflow-y: auto;
  list-style: none;
}

.rotta-route-map__insight {
  display: flex;
  gap: 0.5rem;
  padding: 0.5rem 0.625rem;
  border-radius: 0.75rem;
  background: rgb(var(--slate-12) / 0.035);
  border-inline-start: 3px solid #6b7c93;
}

.rotta-route-map__insight.is-alert {
  background: rgb(194 65 59 / 0.08);
  border-color: #c2413b;
}

.rotta-route-map__insight.is-attention {
  background: rgb(201 139 34 / 0.1);
  border-color: #c98b22;
}

.rotta-route-map__insight-icon {
  flex: 0 0 auto;
  margin-top: 0.125rem;
  color: rgb(var(--slate-11));
}

.rotta-route-map__insight.is-alert .rotta-route-map__insight-icon {
  color: #c2413b;
}

.rotta-route-map__insight.is-attention .rotta-route-map__insight-icon {
  color: #b07a1c;
}

.rotta-route-map__insight-title {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.35;
  color: rgb(var(--slate-12));
}

.rotta-route-map__insight-detail {
  margin: 0.125rem 0 0;
  font-size: 0.75rem;
  line-height: 1.4;
  color: rgb(var(--slate-11));
}

.rotta-route-map__tag {
  display: inline-block;
  margin-inline-start: 0.25rem;
  padding: 0 0.375rem;
  font-size: 0.625rem;
  font-weight: 600;
  vertical-align: 0.1em;
  color: rgb(var(--slate-11));
  background: rgb(var(--slate-12) / 0.07);
  border-radius: 999px;
}

.rotta-route-map__insight-note {
  margin: 0;
  padding: 0 0.75rem 0.625rem;
  font-size: 0.6875rem;
  color: rgb(var(--slate-10));
}

.rotta-route-map__tag.is-sure {
  color: #1a73e8;
  background: rgb(26 115 232 / 0.1);
}

.rotta-route-map__tag.is-check {
  color: #8a6416;
  background: rgb(201 139 34 / 0.14);
}

.rotta-route-map__pegman {
  width: 0.75rem;
  height: 1rem;
  background: #fbbc04;
  -webkit-mask:
    radial-gradient(circle at 50% 22%, #000 0 0.22rem, transparent 0.23rem),
    linear-gradient(#000, #000) 50% 100% / 0.5rem 0.62rem no-repeat;
  mask:
    radial-gradient(circle at 50% 22%, #000 0 0.22rem, transparent 0.23rem),
    linear-gradient(#000, #000) 50% 100% / 0.5rem 0.62rem no-repeat;
}

.rotta-route-map__button:disabled {
  cursor: default;
  opacity: 0.6;
}

.rotta-route-map__button.is-primary {
  color: #fff;
  background: #2f8f5b;
  box-shadow: none;
}

.rotta-route-map__button.is-primary:hover {
  background: #287a4e;
}

.rotta-route-map__canvas {
  position: relative;
  flex: 1 1 auto;
  min-height: 16rem;
  overflow: hidden;
  background: rgb(var(--slate-3));
  border-radius: 1rem;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-route-map__live {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  border: 0;
}

.is-compact .rotta-route-map__canvas {
  min-height: 12rem;
}
</style>

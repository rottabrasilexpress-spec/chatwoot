<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import ConversationAPI from 'dashboard/api/inbox/conversation';
import ContactAPI from 'dashboard/api/contacts';
import { useAccount } from 'dashboard/composables/useAccount';
import RouteMapView from 'dashboard/components-next/RottaMap/RouteMapView.vue';
import { openRouteMap, routeFromProfile } from 'dashboard/helper/rottaRouteMap';
import { shortPlace } from 'dashboard/helper/rottaRoute';

// Sidebar "Mapa": every closed client with its route, and a free search to
// trace any origin → destination. The map uses the same Google route as the
// calculator (by car, no tolls).
const CLOSED_LABEL = 'clientes-fechados';
const MAX_PAGES = 4;

const router = useRouter();
const { accountId } = useAccount();
const clients = ref([]);
const loading = ref(true);
const failed = ref(false);
const search = ref('');
const selectedId = ref(null);
const manualOrigin = ref('');
const manualDestination = ref('');
const manual = ref(null);
// "Vincular cliente": search any client, and the origin and destination the
// AI already collected fill the two fields, ready to trace (still editable).
const linkQuery = ref('');
const linkResults = ref([]);
const linkOpen = ref(false);
const linking = ref(false);
const linked = ref(null);
let linkTimer = null;
let linkAbort = null;

const toClient = conversation => {
  const contact = conversation?.meta?.sender || {};
  const profile = contact.custom_attributes?.rotta_move_profile || {};
  const route = routeFromProfile(profile);
  return {
    id: conversation.id,
    name: contact.name || 'Cliente',
    phone: contact.phone_number || '',
    photo: contact.thumbnail || '',
    origin: route.origin,
    destination: route.destination,
    originCity: shortPlace(profile.origin || route.origin) || '',
    destinationCity: shortPlace(profile.destination || route.destination) || '',
    moveDate: profile.move_date || '',
  };
};

const load = async () => {
  loading.value = true;
  failed.value = false;
  const found = [];
  try {
    for (let page = 1; page <= MAX_PAGES; page += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { data } = await ConversationAPI.get({
        status: 'all',
        assigneeType: 'all',
        labels: [CLOSED_LABEL],
        page,
      });
      const payload = data?.data?.payload || [];
      found.push(...payload.map(toClient));
      if (payload.length < 25) break;
    }
    clients.value = found;
    const first = found.find(item => item.origin && item.destination);
    if (first && !selectedId.value) selectedId.value = first.id;
  } catch (error) {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};

const filtered = computed(() => {
  const term = search.value.trim().toLowerCase();
  if (!term) return clients.value;
  return clients.value.filter(item =>
    [item.name, item.origin, item.destination, item.phone]
      .join(' ')
      .toLowerCase()
      .includes(term)
  );
});

const selected = computed(() =>
  clients.value.find(item => item.id === selectedId.value)
);
const current = computed(() => manual.value || selected.value || null);

const fillFields = item => {
  manualOrigin.value = item.origin || '';
  manualDestination.value = item.destination || '';
};

const pick = item => {
  manual.value = null;
  linked.value = null;
  selectedId.value = item.id;
  fillFields(item);
};

const searchClients = () => {
  clearTimeout(linkTimer);
  const term = linkQuery.value.trim();
  if (term.length < 2) {
    linkResults.value = [];
    linkOpen.value = false;
    return;
  }
  linkTimer = setTimeout(async () => {
    linkAbort?.abort();
    linkAbort = new AbortController();
    linking.value = true;
    try {
      const { data } = await ContactAPI.search(term, 1, 'name', '', {
        signal: linkAbort.signal,
      });
      linkResults.value = (data?.payload || []).slice(0, 8).map(contact => {
        const profile = contact.custom_attributes?.rotta_move_profile || {};
        const route = routeFromProfile(profile);
        return {
          id: `contact-${contact.id}`,
          name: contact.name || contact.phone_number || 'Cliente',
          phone: contact.phone_number || '',
          photo: contact.thumbnail || '',
          conversationId: null,
          origin: route.origin,
          destination: route.destination,
          originCity: shortPlace(profile.origin || route.origin) || '',
          destinationCity:
            shortPlace(profile.destination || route.destination) || '',
        };
      });
      linkOpen.value = true;
    } catch (error) {
      if (error?.name !== 'CanceledError') linkResults.value = [];
    } finally {
      linking.value = false;
    }
  }, 250);
};

const linkClient = item => {
  linked.value = item;
  linkQuery.value = '';
  linkOpen.value = false;
  linkResults.value = [];
  fillFields(item);
  if (item.origin && item.destination) {
    selectedId.value = null;
    manual.value = { ...item, id: 'manual' };
  }
};

const unlinkClient = () => {
  linked.value = null;
};

const traceManual = () => {
  const origin = manualOrigin.value.trim();
  const destination = manualDestination.value.trim();
  if (!origin || !destination) return;
  selectedId.value = null;
  manual.value = {
    ...(linked.value || {}),
    id: 'manual',
    name: linked.value?.name || 'Rota avulsa',
    origin,
    destination,
  };
};

const openWindow = () => {
  if (!current.value) return;
  openRouteMap({
    origin: current.value.origin,
    destination: current.value.destination,
    title: current.value.name,
  });
};

const initials = name =>
  String(name || '?')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map(part => part[0])
    .join('')
    .toUpperCase();
const brokenPhotos = ref({});
const photoOf = item =>
  item?.photo && !brokenPhotos.value[item.photo] ? item.photo : '';
const markBroken = url => {
  brokenPhotos.value = { ...brokenPhotos.value, [url]: true };
};

const openConversation = item =>
  router.push(`/app/accounts/${accountId.value}/conversations/${item.id}`);

onMounted(load);
</script>

<template>
  <section class="rotta-map-page">
    <header class="rotta-map-page__head">
      <div>
        <h1 class="rotta-map-page__title">Mapa</h1>
        <p class="rotta-map-page__lead">
          A rota de carro de cada cliente fechado, da coleta à entrega. Escolha
          um cliente ou trace uma rota avulsa.
        </p>
      </div>
      <form class="rotta-map-page__manual" @submit.prevent="traceManual">
        <div class="rotta-map-page__link">
          <span
            v-if="linked"
            class="rotta-map-page__linked"
            :title="`Endereços de ${linked.name}`"
          >
            <img
              v-if="photoOf(linked)"
              :src="photoOf(linked)"
              alt=""
              class="rotta-map-page__avatar is-small"
              @error="markBroken(linked.photo)"
            />
            <span v-else class="rotta-map-page__avatar is-small">
              {{ initials(linked.name) }}
            </span>
            <span
              class="i-lucide-link size-3.5 text-n-slate-10"
              aria-hidden="true"
            />
            {{ linked.name }}
            <button
              type="button"
              aria-label="Desvincular cliente"
              @click="unlinkClient"
            >
              <span class="i-lucide-x size-3.5" aria-hidden="true" />
            </button>
          </span>
          <label v-else class="rotta-map-page__link-field">
            <span class="i-lucide-user-search size-4" aria-hidden="true" />
            <input
              v-model="linkQuery"
              class="reset-base no-margin"
              type="search"
              placeholder="Vincular cliente (nome ou telefone)"
              aria-label="Vincular cliente"
              autocomplete="off"
              @input="searchClients"
              @focus="linkOpen = linkResults.length > 0"
              @keydown.esc="linkOpen = false"
            />
          </label>
          <ul v-if="linkOpen" class="rotta-map-page__results" role="listbox">
            <li v-if="linking" class="rotta-map-page__result is-note">
              Procurando…
            </li>
            <li
              v-else-if="!linkResults.length"
              class="rotta-map-page__result is-note"
            >
              Nenhum cliente encontrado.
            </li>
            <li v-for="item in linkResults" :key="item.id">
              <button
                type="button"
                class="rotta-map-page__result"
                role="option"
                @click="linkClient(item)"
              >
                <span class="rotta-map-page__who">
                  <img
                    v-if="photoOf(item)"
                    :src="photoOf(item)"
                    alt=""
                    class="rotta-map-page__avatar is-small"
                    @error="markBroken(item.photo)"
                  />
                  <span v-else class="rotta-map-page__avatar is-small">
                    {{ initials(item.name) }}
                  </span>
                  <span class="rotta-map-page__name">{{ item.name }}</span>
                </span>
                <span class="rotta-map-page__route">
                  <template v-if="item.origin || item.destination">
                    <span class="rotta-map-page__city is-collect">
                      {{ item.originCity || item.origin || '—' }}
                    </span>
                    <span aria-hidden="true">→</span>
                    <span class="rotta-map-page__city is-deliver">
                      {{ item.destinationCity || item.destination || '—' }}
                    </span>
                  </template>
                  <template v-else>Sem endereços no perfil</template>
                </span>
              </button>
            </li>
          </ul>
        </div>
        <input
          v-model="manualOrigin"
          class="reset-base no-margin"
          type="text"
          placeholder="Origem (endereço ou cidade)"
          aria-label="Origem"
        />
        <span
          class="i-lucide-arrow-right size-4 text-n-slate-10"
          aria-hidden="true"
        />
        <input
          v-model="manualDestination"
          class="reset-base no-margin"
          type="text"
          placeholder="Destino"
          aria-label="Destino"
        />
        <button
          type="submit"
          :disabled="!manualOrigin.trim() || !manualDestination.trim()"
        >
          Traçar rota
        </button>
      </form>
    </header>

    <div class="rotta-map-page__body">
      <aside class="rotta-map-page__list">
        <label class="rotta-map-page__search">
          <span class="i-lucide-search size-4" aria-hidden="true" />
          <input
            v-model="search"
            class="reset-base no-margin"
            type="search"
            placeholder="Buscar cliente ou cidade"
            aria-label="Buscar cliente ou cidade"
          />
        </label>
        <p class="rotta-map-page__count">
          {{
            loading
              ? 'Carregando clientes fechados…'
              : `${filtered.length} clientes fechados`
          }}
        </p>
        <p v-if="failed" class="rotta-map-page__empty">
          Não foi possível carregar os clientes.
          <button type="button" @click="load">Tentar de novo</button>
        </p>
        <ul class="rotta-map-page__items">
          <li v-for="item in filtered" :key="item.id">
            <button
              type="button"
              class="rotta-map-page__item"
              :class="{ 'is-active': item.id === selectedId && !manual }"
              :disabled="!item.origin || !item.destination"
              @click="pick(item)"
            >
              <span class="rotta-map-page__who">
                <img
                  v-if="photoOf(item)"
                  :src="photoOf(item)"
                  alt=""
                  class="rotta-map-page__avatar is-small"
                  @error="markBroken(item.photo)"
                />
                <span v-else class="rotta-map-page__avatar is-small">
                  {{ initials(item.name) }}
                </span>
                <span class="rotta-map-page__name">{{ item.name }}</span>
              </span>
              <span
                v-if="item.origin && item.destination"
                class="rotta-map-page__route"
              >
                <span class="rotta-map-page__city is-collect">
                  {{ item.originCity || item.origin }}
                </span>
                <span aria-hidden="true">→</span>
                <span class="rotta-map-page__city is-deliver">
                  {{ item.destinationCity || item.destination }}
                </span>
              </span>
              <span v-else class="rotta-map-page__route is-missing">
                Sem origem e destino no perfil
              </span>
              <span v-if="item.moveDate" class="rotta-map-page__date">
                {{ item.moveDate }}
              </span>
            </button>
          </li>
        </ul>
      </aside>

      <div class="rotta-map-page__map">
        <template v-if="current">
          <div class="rotta-map-page__map-head">
            <div class="rotta-map-page__who">
              <img
                v-if="photoOf(current)"
                :src="photoOf(current)"
                alt=""
                class="rotta-map-page__avatar"
                @error="markBroken(current.photo)"
              />
              <span
                v-else-if="current.photo !== undefined"
                class="rotta-map-page__avatar"
              >
                {{ initials(current.name) }}
              </span>
              <div class="min-w-0">
                <p class="rotta-map-page__map-title">{{ current.name }}</p>
                <p v-if="current.phone" class="rotta-map-page__map-phone">
                  {{ current.phone }}
                </p>
              </div>
            </div>
            <div class="flex flex-wrap gap-2">
              <button
                v-if="current.id !== 'manual'"
                type="button"
                class="rotta-map-page__ghost"
                @click="openConversation(current)"
              >
                <span
                  class="i-lucide-message-circle size-4"
                  aria-hidden="true"
                />
                Abrir conversa
              </button>
              <button
                type="button"
                class="rotta-map-page__ghost"
                @click="openWindow"
              >
                <span
                  class="i-lucide-picture-in-picture-2 size-4"
                  aria-hidden="true"
                />
                Abrir em janela
              </button>
            </div>
          </div>
          <RouteMapView
            :origin="current.origin"
            :destination="current.destination"
          />
        </template>
        <div v-else class="rotta-map-page__placeholder">
          <span class="i-lucide-map size-8" aria-hidden="true" />
          <p>
            {{
              loading
                ? 'Carregando…'
                : 'Escolha um cliente na lista ou trace uma rota avulsa.'
            }}
          </p>
        </div>
      </div>
    </div>
  </section>
</template>

<style scoped>
.rotta-map-page {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  width: 100%;
  height: 100%;
  min-height: 0;
  padding: 1.25rem 1.5rem 1.5rem;
  overflow: hidden;
}

.rotta-map-page__head {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

.rotta-map-page__title {
  margin: 0;
  font-size: 1.5rem;
  font-weight: 600;
  letter-spacing: -0.01em;
  color: rgb(var(--slate-12));
}

.rotta-map-page__lead {
  max-width: 36rem;
  margin: 0.25rem 0 0;
  font-size: 0.875rem;
  color: rgb(var(--slate-11));
}

.rotta-map-page__manual {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  padding: 0.5rem;
  background: var(--rotta-contact-panel-bg, rgb(var(--solid-2)));
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-map-page__manual > input {
  flex: 1 1 14rem;
}

.rotta-map-page__manual input,
.rotta-map-page__search input {
  height: 2.25rem;
  padding: 0 0.75rem;
  font-size: 0.875rem;
  font-weight: 400;
  text-overflow: ellipsis;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.12);
}

.rotta-map-page__manual input::placeholder,
.rotta-map-page__search input::placeholder {
  color: rgb(var(--slate-10));
}

.rotta-map-page__manual input {
  min-width: 0;
}

.rotta-map-page__who {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  min-width: 0;
}

.rotta-map-page__avatar {
  display: inline-grid;
  flex: 0 0 auto;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: rgb(var(--slate-11));
  object-fit: cover;
  background: rgb(var(--slate-12) / 0.08);
  border-radius: 999px;
}

.rotta-map-page__avatar.is-small {
  width: 1.625rem;
  height: 1.625rem;
  font-size: 0.625rem;
}

.rotta-map-page__map-phone {
  margin: 0;
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.rotta-map-page__link {
  position: relative;
}

.rotta-map-page__link-field {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  color: rgb(var(--slate-10));
}

.rotta-map-page__link-field input {
  width: 16rem;
}

.rotta-map-page__linked {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  height: 2.25rem;
  padding: 0 0.375rem 0 0.75rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.12);
}

.rotta-map-page__linked button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 1.5rem;
  height: 1.5rem;
  padding: 0;
  color: rgb(var(--slate-11));
  background: transparent;
  border-radius: 999px;
}

.rotta-map-page__results {
  position: absolute;
  top: calc(100% + 0.375rem);
  left: 0;
  z-index: 20;
  width: 22rem;
  max-height: 20rem;
  padding: 0.375rem;
  margin: 0;
  overflow-y: auto;
  list-style: none;
  background: rgb(var(--solid-1));
  border-radius: 1rem;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 16px 40px rgb(0 0 0 / 0.18);
}

.rotta-map-page__result {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  width: 100%;
  height: auto !important;
  padding: 0.5rem 0.625rem !important;
  text-align: start;
  color: inherit !important;
  background: transparent !important;
  border-radius: 0.75rem !important;
}

.rotta-map-page__result:hover {
  background: rgb(var(--slate-12) / 0.05) !important;
}

.rotta-map-page__result.is-note {
  font-size: 0.8125rem;
  color: rgb(var(--slate-11)) !important;
}

.rotta-map-page__manual > button {
  height: 2.25rem;
  padding: 0 1rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: #fff;
  background: #2f8f5b;
  border-radius: 999px;
}

.rotta-map-page__manual > button:disabled {
  opacity: 0.45;
}

.rotta-map-page__body {
  display: grid;
  flex: 1 1 auto;
  grid-template-columns: minmax(16rem, 22rem) minmax(0, 1fr);
  gap: 1rem;
  min-height: 0;
}

.rotta-map-page__list {
  display: flex;
  flex-direction: column;
  min-height: 0;
  padding: 0.75rem;
  background: var(--rotta-contact-panel-bg, rgb(var(--solid-2)));
  border-radius: 1.125rem;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-map-page__search {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  color: rgb(var(--slate-10));
}

.rotta-map-page__search input {
  flex: 1 1 auto;
  min-width: 0;
}

.rotta-map-page__count {
  margin: 0.625rem 0.25rem 0.375rem;
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.rotta-map-page__empty {
  margin: 0.5rem 0.25rem;
  font-size: 0.8125rem;
  color: rgb(var(--ruby-11));
}

.rotta-map-page__empty button {
  text-decoration: underline;
}

.rotta-map-page__items {
  flex: 1 1 auto;
  min-height: 0;
  padding: 0;
  margin: 0;
  overflow-y: auto;
  list-style: none;
}

.rotta-map-page__item {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  width: 100%;
  padding: 0.625rem 0.75rem;
  margin-bottom: 0.25rem;
  text-align: start;
  border-radius: 0.875rem;
  transition: background-color 150ms ease;
}

.rotta-map-page__item:hover:not(:disabled) {
  background: rgb(var(--slate-12) / 0.05);
}

.rotta-map-page__item.is-active {
  background: rgb(var(--solid-1));
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.1);
}

.rotta-map-page__item:disabled {
  opacity: 0.55;
}

.rotta-map-page__name {
  font-size: 0.875rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
}

.rotta-map-page__route {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem;
  font-size: 0.8125rem;
  color: rgb(var(--slate-11));
}

.rotta-map-page__route.is-missing {
  font-style: italic;
}

.rotta-map-page__city.is-collect {
  color: #2f8f5b;
}

.rotta-map-page__city.is-deliver {
  color: #c2413b;
}

.rotta-map-page__date {
  font-size: 0.75rem;
  color: rgb(var(--slate-10));
}

.rotta-map-page__map {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  min-width: 0;
  min-height: 0;
  padding: 1rem;
  background: var(--rotta-contact-panel-bg, rgb(var(--solid-2)));
  border-radius: 1.125rem;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.08);
}

.rotta-map-page__map-head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.rotta-map-page__map-title {
  margin: 0;
  font-size: 1rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
}

.rotta-map-page__ghost {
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
}

.rotta-map-page__ghost:hover {
  background: rgb(var(--slate-3));
}

.rotta-map-page__placeholder {
  display: grid;
  flex: 1 1 auto;
  place-content: center;
  justify-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  color: rgb(var(--slate-11));
}

@media (max-width: 900px) {
  .rotta-map-page {
    padding: 1rem 1rem 6rem;
    overflow-y: auto;
  }

  .rotta-map-page__body {
    flex: none;
    grid-template-columns: 1fr;
  }

  /* The page scrolls as a whole on small screens: give the client list a
     real height instead of letting the grid squeeze it to a sliver. */
  .rotta-map-page__list {
    height: 18rem;
  }

  .rotta-map-page__map {
    min-height: 32rem;
  }

  .rotta-map-page__manual {
    border-radius: 1.125rem;
  }

  .rotta-map-page__manual input,
  .rotta-map-page__link {
    width: 100%;
  }

  .rotta-map-page__link-field input {
    flex: 1 1 auto;
    width: auto;
    min-width: 0;
  }

  /* Origem and Destino stack, so the arrow between them has nothing to point at. */
  .rotta-map-page__manual > .i-lucide-arrow-right {
    display: none;
  }
}
</style>

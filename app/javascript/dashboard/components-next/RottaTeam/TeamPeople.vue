<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaTeamAPI from 'dashboard/api/rottaTeam';
import MemberCare from './MemberCare.vue';
import TeamInvites from './TeamInvites.vue';
import { isMaster, roleOf } from 'dashboard/helper/rottaTeam';
import { openTraining } from 'dashboard/helper/rottaTraining';

// Everybody of the company, with the role and what it allows.
const REFRESH = 30000;
const people = ref([]);
const invites = ref([]);
const permissions = ref([]);
const left = ref([]);
const busy = ref(false);
// Where the last click failed: 'invite' or 'member'.
const failure = ref({ at: '', text: '' });
const loading = ref(true);
const failed = ref(false);
const chosen = ref(null);
let timer = 0;

const take = ({ data }) => {
  people.value = data.people;
  invites.value = data.invites || [];
  permissions.value = data.permissions || [];
  left.value = data.left || [];
};
const act = async (at, body, done) => {
  if (busy.value) return;
  busy.value = true;
  failure.value = { at: '', text: '' };
  try {
    take(await RottaTeamAPI[at](body));
    done?.();
  } catch (error) {
    failure.value = {
      at,
      text:
        error?.response?.data?.error ||
        'Não deu certo agora. Confira a internet e tente de novo.',
    };
  } finally {
    busy.value = false;
  }
};
const problem = at => (failure.value.at === at ? failure.value.text : '');
const load = async () => {
  try {
    const answer = await RottaTeamAPI.show();
    // An answer from before a click does not undo what the click showed.
    if (!busy.value) take(answer);
    failed.value = false;
  } catch {
    failed.value = !people.value.length;
  } finally {
    loading.value = false;
  }
};
const retry = () => {
  loading.value = true;
  load();
};
onMounted(() => {
  load();
  timer = setInterval(() => !document.hidden && load(), REFRESH);
});
onBeforeUnmount(() => clearInterval(timer));

const person = computed(
  () =>
    people.value.find(({ id }) => id === chosen.value) ||
    people.value.find(({ me }) => me) ||
    people.value[0]
);
const role = computed(() => roleOf(person.value?.role));
const online = computed(() => people.value.filter(item => item.online).length);
const initials = name =>
  String(name || '?')
    .split(/\s+/)
    .slice(0, 2)
    .map(word => word[0] || '')
    .join('')
    .toUpperCase();
const moment = value =>
  new Intl.DateTimeFormat('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    timeZone: 'America/Sao_Paulo',
  }).format(new Date(value));
const presence = item => {
  if (item.hidden) return 'Presença reservada';
  if (item.paused) return 'Acesso em pausa';
  if (item.online) return 'Online agora';
  return item.seen_at ? `Visto em ${moment(item.seen_at)}` : 'Fora do chat';
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="team">
    <p v-if="loading" class="team__state" role="status">
      <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Abrindo a
      equipe…
    </p>
    <div v-else-if="failed" class="team__state" role="alert">
      A equipe não carregou.
      <button type="button" class="fin-btn" @click="retry">
        Tentar de novo
      </button>
    </div>
    <template v-else>
      <header class="team__head">
        <h2>Sua equipe</h2>
        <p>
          {{ people.length }} {{ people.length === 1 ? 'pessoa' : 'pessoas' }},
          {{ online }} online agora
        </p>
        <button type="button" class="fin-btn" @click="openTraining('preview')">
          <Icon icon="i-lucide-graduation-cap" /> Ver a integração
        </button>
      </header>
      <TeamInvites
        :invites="invites"
        :busy="busy"
        :error="problem('invite')"
        @act="(body, done) => act('invite', body, done)"
      />
      <div class="team__grid">
        <ul class="team__list" aria-label="Pessoas da equipe">
          <li v-for="item in people" :key="item.id">
            <button
              type="button"
              :aria-pressed="item.id === person.id"
              :class="{ 'is-on': item.id === person.id }"
              @click="chosen = item.id"
            >
              <span class="team__face" :class="{ 'is-online': item.online }">
                <img v-if="item.photo" :src="item.photo" alt="" />
                <template v-else>{{ initials(item.name) }}</template>
              </span>
              <span class="team__who">
                <b>{{ item.name }}{{ item.me ? ' (você)' : '' }}</b>
                <small>{{ presence(item) }}</small>
              </span>
              <span class="team__role" :class="`is-${item.role || 'none'}`">
                <Icon :icon="roleOf(item.role).icon" />
                {{ roleOf(item.role).name }}
              </span>
            </button>
          </li>
        </ul>

        <section v-if="person" class="team__card" :aria-label="person.name">
          <header>
            <span class="team__face is-big">
              <img v-if="person.photo" :src="person.photo" alt="" />
              <template v-else>{{ initials(person.name) }}</template>
            </span>
            <h3>{{ person.name }}</h3>
            <p>{{ person.email }}</p>
            <span class="team__role" :class="`is-${person.role || 'none'}`">
              <Icon :icon="role.icon" /> {{ role.name }}
            </span>
          </header>
          <p>{{ role.about }}</p>
          <ul v-if="role.can.length">
            <li v-for="line in role.can" :key="line">
              <Icon icon="i-lucide-check" /> {{ line }}
            </li>
          </ul>
          <MemberCare
            v-if="
              person.role === 'agent' ||
              (isMaster() && person.role !== 'master')
            "
            :person="person"
            :permissions="permissions"
            :busy="busy"
            :error="problem('member')"
            @act="(body, done) => act('member', body, done)"
          />
        </section>
      </div>
      <details v-if="left.length" class="team__left">
        <summary>Já saíram ({{ left.length }})</summary>
        <p v-for="gone in left" :key="gone.id">
          <b>{{ gone.name }}</b> saiu em {{ moment(gone.at)
          }}{{ gone.reason ? `. ${gone.reason}` : '' }}
        </p>
      </details>
    </template>
  </div>
</template>

<style scoped>
.team {
  padding: 0 0.375rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.team__state {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  padding: 4rem 1rem;
  margin: 0;
}

.team__head {
  display: grid;
  grid-template-columns: 1fr auto;
  align-items: center;
  margin-bottom: 1rem;
}

.team__head .fin-btn {
  grid-row: 1 / 3;
  grid-column: 2;
  min-height: 2.25rem;
}

.team h2,
.team h3,
.team p {
  margin: 0;
}

.team h2 {
  font-size: 1.25rem;
  font-weight: 700;
  letter-spacing: -0.015em;
  color: var(--f-ink);
}

.team__grid {
  display: grid;
  grid-template-columns: minmax(0, 1.25fr) minmax(0, 1fr);
  gap: 1rem;
  align-items: start;
}

.team__list {
  padding: 0.25rem;
  margin: 0;
  list-style: none;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.team__list button {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  min-height: 3.5rem;
  padding: 0.5rem 0.625rem;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.8125rem;
  transition: background-color 120ms ease;
}

.team__list .is-on {
  background: var(--f-field);
}

.team__who {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.team__who b {
  overflow: hidden;
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.team__who small {
  font-size: 0.75rem;
}

.team__face {
  position: relative;
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  font-size: 0.8125rem;
  font-weight: 650;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 999px;
}

.team__face img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  border-radius: inherit;
}

.team__face.is-online::after {
  position: absolute;
  inset-inline-end: 0;
  bottom: 0;
  width: 0.625rem;
  height: 0.625rem;
  content: '';
  background: var(--f-sage-fill);
  border: 2px solid var(--f-card);
  border-radius: 999px;
}

.team__face.is-big {
  width: 4rem;
  height: 4rem;
  font-size: 1.25rem;
}

.team__role {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.25rem;
  align-items: center;
  padding: 0.1875rem 0.5625rem;
  font-size: 0.75rem;
  font-weight: 600;
  white-space: nowrap;
  background: var(--f-field);
  border-radius: 999px;
}

.team__role.is-master {
  color: color-mix(in srgb, var(--f-amber), var(--f-ink) 25%);
  background: var(--f-amber-soft);
}

.team__role.is-manager {
  color: color-mix(in srgb, var(--f-sage), var(--f-ink) 25%);
  background: var(--f-sage-soft);
}

.team__card {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 1.25rem;
  line-height: 1.5;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.team__card header {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  align-items: center;
  text-align: center;
}

.team__card header p {
  font-size: 0.8125rem;
  overflow-wrap: anywhere;
}

.team__card h3 {
  margin-top: 0.375rem;
  font-size: 1.0625rem;
  font-weight: 650;
  color: var(--f-ink);
}

.team__card ul {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.team__card li {
  display: flex;
  gap: 0.5rem;
  color: var(--f-ink);
}

.team__card li > :first-child {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  margin-top: 0.1875rem;
  color: var(--f-sage);
}

.team__left {
  padding: 0.75rem 1rem;
  margin-top: 1rem;
  font-size: 0.8125rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.team__left summary {
  font-weight: 600;
  color: var(--f-ink);
  cursor: pointer;
}

.team__left p {
  margin-top: 0.5rem;
}

@media (hover: hover) {
  .team__list button:hover {
    background: var(--f-field);
  }
}

@media (max-width: 767px) {
  .team__grid {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>

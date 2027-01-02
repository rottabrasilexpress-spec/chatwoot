<script setup>
import { computed, reactive, ref, watch } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  DAYS,
  hoursText,
  isMaster,
  permissionGroups,
  trainingHelp,
  trainingText,
} from 'dashboard/helper/rottaTeam';

// What a lead does with one person who answers customers. Of everybody else the
// master only chooses who may skip "Novidades".
const props = defineProps({
  person: { type: Object, required: true },
  permissions: { type: Array, required: true },
  busy: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['act']);

const act = (op, more, done) =>
  emit('act', { op, user_id: props.person.id, ...more }, done);
const groups = computed(() => permissionGroups(props.permissions));

const editing = ref(false);
const hours = reactive({ days: [], from: '08:00', to: '18:00' });
const leaving = ref(false);
const asking = ref(false);
const stopAsking = () => {
  asking.value = false;
};
const reason = ref('');
watch(
  () => props.person.id,
  () => {
    editing.value = false;
    leaving.value = false;
    asking.value = false;
    reason.value = '';
  }
);
const editHours = () => {
  Object.assign(
    hours,
    { days: [1, 2, 3, 4, 5], from: '08:00', to: '18:00' },
    props.person.hours || {}
  );
  hours.days = [...hours.days];
  editing.value = true;
};
const toggleDay = day => {
  hours.days = hours.days.includes(day)
    ? hours.days.filter(item => item !== day)
    : [...hours.days, day];
};
const close = () => {
  editing.value = false;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="care">
    <p v-if="person.blocked" class="care__out" role="status">
      <Icon icon="i-lucide-circle-pause" />
      {{ person.paused ? 'Acesso em pausa' : 'Fora do horário agora' }}
    </p>
    <p v-if="error" role="alert" class="care__error">{{ error }}</p>

    <section v-if="isMaster()">
      <h4>Novidades</h4>
      <button
        type="button"
        role="switch"
        class="care__row"
        :aria-checked="!!person.skip_news"
        :disabled="busy"
        @click="act('news', { skip: !person.skip_news })"
      >
        <span>
          <b>Pode pular as novidades</b>
          <small>
            {{
              person.skip_news
                ? 'Aparece o botão para fechar sem ver tudo'
                : 'Precisa passar por todas as telas uma vez'
            }}
          </small>
        </span>
        <i aria-hidden="true" />
      </button>
    </section>

    <template v-if="person.role === 'agent'">
      <section v-if="person.training">
        <h4>Integração</h4>
        <div class="care__row">
          <span>
            <b>{{ trainingText(person.training) }}</b>
            <small v-if="person.training.total">
              Acertou {{ person.training.score }} de
              {{ person.training.total }} na prova, de primeira
            </small>
            <progress
              v-else
              :value="person.training.done"
              :max="person.training.chapters"
              aria-label="Capítulos feitos"
            />
            <small v-if="trainingHelp(person.training)">
              {{ trainingHelp(person.training) }}
            </small>
          </span>
          <button
            v-if="!asking && person.training.started_at"
            type="button"
            class="fin-btn"
            @click="asking = true"
          >
            Pedir de novo
          </button>
        </div>
        <form v-if="asking" @submit.prevent="act('training', {}, stopAsking)">
          <p>
            A integração abre na tela de {{ person.name }} agora, do começo. A
            nota anterior sai.
          </p>
          <div class="care__actions">
            <button type="button" class="fin-btn" @click="stopAsking">
              Voltar
            </button>
            <button type="submit" class="fin-btn is-main" :disabled="busy">
              Sim, pedir de novo
            </button>
          </div>
        </form>
      </section>
      <section>
        <h4>Acesso</h4>
        <div class="care__row">
          <span>
            <b>Horário</b>
            <small>{{ hoursText(person.hours) }}</small>
          </span>
          <button
            v-if="!editing"
            type="button"
            class="fin-btn"
            @click="editHours"
          >
            Mudar
          </button>
        </div>
        <form
          v-if="editing"
          class="care__hours"
          @submit.prevent="act('hours', { hours: { ...hours } }, close)"
        >
          <div role="group" aria-label="Dias de trabalho">
            <button
              v-for="(day, index) in DAYS"
              :key="day.name"
              type="button"
              role="checkbox"
              :aria-checked="hours.days.includes(index)"
              :aria-label="day.name"
              @click="toggleDay(index)"
            >
              {{ day.short }}
            </button>
          </div>
          <label>Das <input v-model="hours.from" type="time" required /></label>
          <label>às <input v-model="hours.to" type="time" required /></label>
          <div class="care__actions">
            <button
              v-if="person.hours"
              type="button"
              class="fin-btn"
              :disabled="busy"
              @click="act('hours', { hours: null }, close)"
            >
              Sem limite
            </button>
            <button type="button" class="fin-btn" @click="close">Voltar</button>
            <button type="submit" class="fin-btn is-main" :disabled="busy">
              Salvar
            </button>
          </div>
        </form>
        <div class="care__row">
          <span>
            <b>{{ person.paused ? 'Liberar o acesso' : 'Pausar o acesso' }}</b>
            <small>
              {{
                person.paused
                  ? 'A pessoa volta a entrar na hora'
                  : 'Sai do chat agora e só volta quando você liberar'
              }}
            </small>
          </span>
          <button
            type="button"
            class="fin-btn"
            :disabled="busy"
            @click="act('pause', { paused: !person.paused })"
          >
            {{ person.paused ? 'Liberar' : 'Pausar' }}
          </button>
        </div>
        <div class="care__row">
          <span>
            <b>Desconectar aparelhos</b>
            <small>Precisa entrar de novo com a senha</small>
          </span>
          <button
            type="button"
            class="fin-btn"
            :disabled="busy"
            @click="act('disconnect')"
          >
            Desconectar
          </button>
        </div>
      </section>

      <section v-for="group in groups" :key="group.name">
        <h4>{{ group.name }}</h4>
        <button
          v-for="item in group.items"
          :key="item.key"
          type="button"
          role="switch"
          class="care__row"
          :aria-checked="!!person.can?.[item.key]"
          :disabled="busy"
          @click="
            act('permissions', {
              permissions: { [item.key]: !person.can?.[item.key] },
            })
          "
        >
          <span>
            <b>{{ item.name }}</b>
            <small>{{ item.about }}</small>
          </span>
          <i aria-hidden="true" />
        </button>
      </section>

      <section>
        <h4>Saída</h4>
        <div v-if="!leaving" class="care__row">
          <span>
            <b>Demitir</b>
            <small>Fecha a conta. As conversas e o histórico ficam</small>
          </span>
          <button
            type="button"
            class="fin-btn care__danger"
            @click="leaving = true"
          >
            Demitir
          </button>
        </div>
        <form v-else @submit.prevent="act('dismiss', { reason })">
          <p>
            {{ person.name }} perde o acesso na hora, em todos os aparelhos.
            Para voltar, precisa de um convite novo.
          </p>
          <label>
            Motivo, se quiser guardar
            <input v-model="reason" type="text" maxlength="300" />
          </label>
          <div class="care__actions">
            <button type="button" class="fin-btn" @click="leaving = false">
              Voltar
            </button>
            <button
              type="submit"
              class="fin-btn care__danger is-sure"
              :disabled="busy"
            >
              {{ busy ? 'Fechando…' : 'Sim, demitir' }}
            </button>
          </div>
        </form>
      </section>
    </template>
  </div>
</template>

<style scoped>
.care,
.care section {
  display: flex;
  flex-direction: column;
}

.care {
  gap: 1.125rem;
}

.care .care__out,
.care .care__error {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.5rem 0.75rem;
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
}

.care h4 {
  margin: 0 0 0.25rem;
  font-size: 0.8125rem;
  font-weight: 650;
  color: var(--f-ink-2);
}

.care__row {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  min-height: 3rem;
  padding: 0.5rem 0;
  margin: 0;
  text-align: start;
  background: transparent;
  border: 0;
  border-bottom: 0.5px solid var(--f-line);
}

.care section > .care__row:last-child {
  border-bottom: 0;
}

.care__row > span {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
  line-height: 1.35;
}

.care__row b {
  font-weight: 550;
  color: var(--f-ink);
}

.care__row small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.care__row > i {
  position: relative;
  flex-shrink: 0;
  width: 2.75rem;
  height: 1.625rem;
  background: color-mix(in srgb, var(--f-ink), transparent 78%);
  border-radius: 999px;
  transition: background-color 180ms ease;
}

.care__row > i::after {
  position: absolute;
  inset-block-start: 0.125rem;
  inset-inline-start: 0.125rem;
  width: 1.375rem;
  height: 1.375rem;
  content: '';
  background: #fff;
  border-radius: 999px;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.25);
  transition: transform 180ms ease;
}

.care__row[aria-checked='true'] > i {
  background: var(--f-sage-fill);
}

.care__row[aria-checked='true'] > i::after {
  transform: translateX(1.125rem);
}

.care form {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem;
  align-items: center;
  padding: 0.75rem;
  margin: 0.25rem 0;
  background: var(--f-field);
  border-radius: 0.875rem;
}

.care__hours > div:first-child {
  display: flex;
  gap: 0.25rem;
  width: 100%;
}

.care__hours [role='checkbox'] {
  flex: 1;
  min-height: 2.25rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink-2);
  background: var(--f-card);
  border: 0;
  border-radius: 0.625rem;
}

.care__hours [aria-checked='true'] {
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
}

.care label {
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.care input {
  display: inline-block;
  width: auto;
  height: 2.25rem !important;
  padding: 0 0.625rem;
  margin: 0 !important;
  font-size: 1rem;
  color: var(--f-ink);
  background: var(--f-card);
  border: 0;
  border-radius: 0.625rem;
}

.care input[type='text'] {
  display: block;
  width: 100%;
  margin-top: 0.375rem !important;
}

.care label:has([type='text']) {
  width: 100%;
}

.care__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  justify-content: flex-end;
  width: 100%;
}

.care__danger {
  color: var(--f-bad, #9a3f37);
}

.dark .care__danger {
  color: #f0967f;
}

.care .care__danger.is-sure {
  color: #fff;
  background: var(--f-bad, #9a3f37);
}

.care progress {
  width: 100%;
  height: 0.3125rem;
  margin-top: 0.375rem;
  overflow: hidden;
  appearance: none;
  background: var(--f-line);
  border: 0;
  border-radius: 999px;
}

.care progress::-webkit-progress-bar {
  background: var(--f-line);
}

.care progress::-webkit-progress-value {
  background: var(--f-accent);
}

.care progress::-moz-progress-bar {
  background: var(--f-accent);
}

.care form p {
  margin: 0;
}

@media (prefers-reduced-motion: reduce) {
  .care__row > i,
  .care__row > i::after {
    transition: none;
  }
}
</style>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { formatBRL } from 'dashboard/helper/rottaPayments';
import { hubDayLabel } from 'dashboard/helper/rottaHubTrail';

// What the pop-up of "Novo transporte" shows (MoveDialog.vue runs it): the two
// choices, exactly what each one does, and the button that confirms.
const props = defineProps({
  who: { type: String, required: true },
  // The number of the move that would begin.
  next: { type: Number, default: 2 },
  info: { type: Object, default: null },
  // { key, name, text, doc } of what was already made for this move.
  docs: { type: Array, default: () => [] },
  picked: { type: Object, default: () => new Set() },
  hasSigned: { type: Boolean, default: false },
  canGo: { type: Boolean, default: false },
  busy: { type: Boolean, default: false },
  loading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['toggle', 'run', 'close']);
const choice = defineModel('choice', { type: String, default: '' });
const since = defineModel('since', { type: String, default: '' });
const agreed = defineModel('agreed', { type: Boolean, default: false });

const WAITING = ['sent', 'viewed', 'partial'];
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'America/Sao_Paulo',
}).format(new Date());
const chosen = computed(() =>
  props.docs.filter(item => props.picked.has(item.key))
);
const hasWaiting = computed(() =>
  chosen.value.some(item => WAITING.includes(item.doc.state))
);
const losesContract = computed(() =>
  chosen.value.some(
    item => item.key === 'contract' && item.doc.state === 'signed'
  )
);
const goText = computed(() => {
  if (props.busy) return 'Um instante…';
  if (choice.value === 'new') return `Começar o ${props.next}º transporte`;
  if (choice.value === 'undo') return 'Desfazer o novo transporte';
  if (choice.value !== 'clear') return 'Escolha uma opção';
  return chosen.value.length === 1
    ? 'Apagar 1 documento'
    : `Apagar ${chosen.value.length} documentos`;
});
</script>

<template>
  <div class="move-ask">
    <div class="move-ask__body" :aria-busy="loading || busy">
      <template v-if="choice === 'undo'">
        <h2>Desfazer o novo transporte?</h2>
        <ul class="move-ask__facts">
          <li>
            <span class="i-lucide-undo-2" aria-hidden="true" />
            O chat volta a mostrar o transporte anterior, com os documentos
            dele.
          </li>
          <li>
            <span class="i-lucide-user-round" aria-hidden="true" />
            O perfil da mudança volta a ser o de antes.
          </li>
          <li class="is-warn">
            <span class="i-lucide-triangle-alert" aria-hidden="true" />
            O que foi preenchido no transporte novo sai da tela.
          </li>
        </ul>
      </template>
      <template v-else>
        <h2>{{ who }} vai mudar de novo?</h2>
        <div
          class="move-ask__options"
          role="radiogroup"
          aria-label="O que fazer"
        >
          <button
            type="button"
            role="radio"
            class="move-ask__option"
            :class="{ 'is-on': choice === 'new' }"
            :aria-checked="choice === 'new'"
            :disabled="busy"
            @click="choice = 'new'"
          >
            <span class="move-ask__icon i-lucide-truck" aria-hidden="true" />
            <span class="min-w-0 flex-1">
              <strong>Sim, é um novo transporte</strong>
              <small>
                Abre tudo em branco e guarda o anterior. Nada é apagado.
              </small>
            </span>
            <span class="move-ask__dot" aria-hidden="true" />
          </button>
          <button
            type="button"
            role="radio"
            class="move-ask__option"
            :class="{ 'is-on': choice === 'clear' }"
            :aria-checked="choice === 'clear'"
            :disabled="busy || !docs.length"
            @click="choice = 'clear'"
          >
            <span class="move-ask__icon i-lucide-file-x-2" aria-hidden="true" />
            <span class="min-w-0 flex-1">
              <strong>Não, quero refazer os documentos deste</strong>
              <small>
                Continua no mesmo transporte e apaga os documentos que você
                marcar.
              </small>
            </span>
            <span class="move-ask__dot" aria-hidden="true" />
          </button>
        </div>

        <section v-if="choice === 'new'" class="move-ask__what">
          <h3>O que vai acontecer</h3>
          <ul class="move-ask__facts">
            <li>
              <span class="i-lucide-archive" aria-hidden="true" />
              O transporte atual fica guardado, com contrato, inventário, ordem
              de serviço e pagamentos.
            </li>
            <li>
              <span class="i-lucide-file-plus-2" aria-hidden="true" />
              O hub e o chat abrem o {{ next }}º transporte de {{ who }}, sem
              endereço, itens, valor, datas e motorista.
            </li>
            <li>
              <span class="i-lucide-calendar-check" aria-hidden="true" />
              A etiqueta e o Calendário só mudam quando o contrato novo for
              feito.
            </li>
            <li v-if="info?.remaining" class="is-warn">
              <span class="i-lucide-wallet" aria-hidden="true" />
              Ainda falta receber {{ formatBRL(info.remaining) }} do transporte
              atual. A cobrança continua no Financeiro.
            </li>
            <li v-if="info?.delivery_on" class="is-warn">
              <span class="i-lucide-triangle-alert" aria-hidden="true" />
              A entrega atual é {{ hubDayLabel(info.delivery_on) }}. Quando o
              contrato novo for feito, o Calendário passa a mostrar só as datas
              dele.
            </li>
          </ul>
          <label class="move-ask__since">
            <span>
              Desde que dia a conversa fala do novo transporte?
              <small>
                A IA lê só dali para frente, para não misturar com o anterior.
              </small>
            </span>
            <input
              v-model="since"
              type="date"
              class="fin-input"
              :max="today"
              :disabled="busy || loading"
            />
          </label>
        </section>

        <section v-else-if="choice === 'clear'" class="move-ask__what">
          <h3>O que apagar</h3>
          <div class="move-ask__docs">
            <label v-for="item in docs" :key="item.key">
              <input
                type="checkbox"
                :checked="picked.has(item.key)"
                :disabled="busy"
                @change="emit('toggle', item.key)"
              />
              <strong>{{ item.name }}</strong>
              <small>{{ item.text }}</small>
            </label>
          </div>
          <ul class="move-ask__facts">
            <li v-if="hasWaiting">
              <span class="i-lucide-link-2-off" aria-hidden="true" />
              O que espera assinatura é cancelado na ClickSign. O link que o
              cliente recebeu para de funcionar.
            </li>
            <li>
              <span class="i-lucide-archive" aria-hidden="true" />
              Os documentos saem da tela e ficam em Arquivados, no hub.
            </li>
            <li>
              <span class="i-lucide-shield-check" aria-hidden="true" />
              Valor, datas, motorista e pagamentos continuam como estão.
            </li>
            <li v-if="losesContract" class="is-warn">
              <span class="i-lucide-wallet" aria-hidden="true" />
              O Financeiro deste transporte some da tela até o novo contrato ser
              assinado.
            </li>
          </ul>
        </section>
      </template>

      <p v-if="error" class="move-ask__error" role="alert">
        <span class="i-lucide-circle-alert size-4" aria-hidden="true" />
        {{ error }}
      </p>
    </div>

    <label v-if="choice === 'clear' && hasSigned" class="move-ask__agree">
      <input v-model="agreed" type="checkbox" :disabled="busy" />
      Entendi: o documento já assinado vai precisar ser assinado de novo.
    </label>
    <footer class="move-ask__foot">
      <button
        type="button"
        class="fin-btn"
        :disabled="busy"
        @click="emit('close')"
      >
        Cancelar
      </button>
      <button
        type="button"
        class="fin-btn"
        :class="choice === 'clear' ? 'is-danger' : 'is-main'"
        :disabled="!canGo"
        @click="emit('run')"
      >
        <span
          v-if="busy"
          class="i-lucide-loader-circle size-4 motion-safe:animate-spin"
          aria-hidden="true"
        />
        {{ goText }}
      </button>
    </footer>
  </div>
</template>

<style scoped>
.move-ask {
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
}

.move-ask__body {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 1rem;
  min-height: 0;
  padding: 1.125rem 1.25rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-width: thin;
}

.move-ask h2 {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.02em;
}

.move-ask h3 {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
}

.move-ask__options {
  display: grid;
  gap: 0.625rem;
}

.move-ask__option {
  display: flex;
  gap: 0.875rem;
  align-items: center;
  width: 100%;
  padding: 0.875rem 1rem;
  text-align: start;
  background: var(--f-card);
  border: 0;
  border-radius: 1rem;
  box-shadow: 0 0 0 1px var(--f-line);
  transition: box-shadow 150ms ease;
}

.move-ask__option.is-on {
  box-shadow: 0 0 0 2px var(--f-accent);
}

.move-ask__option:disabled {
  opacity: 0.55;
}

.move-ask__icon {
  flex: 0 0 auto;
  width: 1.375rem;
  height: 1.375rem;
  color: var(--f-accent);
}

.move-ask__option strong,
.move-ask__option small {
  display: block;
}

.move-ask__option strong {
  font-size: 0.9375rem;
  font-weight: 650;
}

.move-ask__option small {
  margin-top: 0.125rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.move-ask__dot {
  flex: 0 0 auto;
  width: 1.25rem;
  height: 1.25rem;
  border: 1.5px solid var(--f-ink-3);
  border-radius: 999px;
}

.is-on .move-ask__dot {
  border: 0.375rem solid var(--f-accent);
}

.move-ask__what {
  display: grid;
  gap: 0.75rem;
}

.move-ask__facts {
  display: grid;
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.move-ask__facts li {
  display: flex;
  gap: 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.move-ask__facts li > span {
  flex: 0 0 auto;
  width: 1rem;
  height: 1rem;
  margin-top: 0.125rem;
  color: var(--f-sage);
}

.move-ask__facts li.is-warn {
  padding: 0.625rem 0.75rem;
  font-weight: 550;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
}

.move-ask__facts li.is-warn > span {
  color: inherit;
}

.move-ask__since {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem 1rem;
  align-items: center;
  justify-content: space-between;
  padding: 0.875rem 1rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.move-ask__since > span {
  flex: 1 1 14rem;
}

.move-ask__since small {
  display: block;
  line-height: 1.4;
  margin-top: 0.125rem;
  font-size: 0.75rem;
  font-weight: 400;
  color: var(--f-ink-2);
}

.rotta-fin .move-ask__since input.fin-input {
  flex: 0 1 11rem;
  width: 11rem;
}

.move-ask__docs {
  display: grid;
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.move-ask__docs label {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  min-height: 2.75rem;
  padding: 0.5rem 1rem;
  margin: 0;
  font-size: 0.8125rem;
}

.move-ask__docs label + label {
  border-top: 1px solid var(--f-line);
}

.move-ask__docs strong {
  flex: 1 1 auto;
  font-weight: 600;
}

.move-ask__docs small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.move-ask input[type='checkbox'] {
  flex: 0 0 auto;
  width: 1.125rem;
  height: 1.125rem;
  margin: 0;
  accent-color: var(--f-accent);
}

.move-ask__agree {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  flex: 0 0 auto;
  padding: 0.75rem 1rem;
  margin: 0.5rem 1.25rem 0.75rem;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.4;
  color: var(--f-brick);
  background: var(--f-brick-soft);
  border-radius: 1rem;
}

.move-ask__error {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.75rem 0.875rem;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-brick);
  background: var(--f-brick-soft);
  border-radius: 0.875rem;
}

.move-ask__foot {
  display: flex;
  flex: 0 0 auto;
  gap: 0.625rem;
  justify-content: flex-end;
  padding: 0.75rem 1.25rem calc(0.75rem + env(safe-area-inset-bottom));
  background: var(--f-paper);
  border-top: 1px solid var(--f-line);
}

.move-ask__foot .fin-btn {
  min-height: 2.25rem;
}

.rotta-fin .fin-btn.is-danger {
  color: #fff;
  background: linear-gradient(180deg, #b95a50, #9c433a);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.2),
    0 1px 2px rgb(90 30 25 / 0.3);
}

@media (max-width: 40rem) {
  .move-ask__foot .fin-btn:last-child {
    flex: 1 1 auto;
  }
}
</style>

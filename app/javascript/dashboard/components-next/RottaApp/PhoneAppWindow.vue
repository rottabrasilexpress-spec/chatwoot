<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref } from 'vue';
import QRCode from 'qrcode';
import RottaPushAPI from 'dashboard/api/rottaPush';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  closePhoneApp,
  deviceOf,
  install,
  isInsideAnotherApp,
  isInstalled,
  noticeAddress,
  phoneApp,
  readNotices,
  turnOffNotices,
  turnOnNotices,
} from 'dashboard/helper/phoneApp';
import RottaWindow from '../RottaWindow/RottaWindow.vue';

const PUSH_KEY = 'rotta_push';
const ICON = '/brand-assets/app/icon-192.png?v=2';
const MODES = [
  {
    key: 'person',
    name: 'Quando precisar de uma pessoa',
    text: 'Cliente com Caio Atenção ou que respondeu a alguém da equipe. O que a Isabela resolve não avisa.',
  },
  {
    key: 'all',
    name: 'Todas as mensagens',
    text: 'Cada mensagem de cliente, até as que a Isabela responde. São muitas por dia.',
  },
];
const STEPS = {
  iphone: [
    {
      icon: 'i-lucide-share',
      title: 'Toque em Compartilhar',
      text: 'No Safari, é o quadrado com a seta para cima. Se não aparecer, toque nos três pontinhos.',
    },
    {
      icon: 'i-lucide-square-plus',
      title: 'Escolha Adicionar à Tela de Início',
      text: 'Role a lista para baixo até encontrar.',
    },
    {
      icon: 'i-lucide-check',
      title: 'Toque em Adicionar',
      text: 'O ícone do RottaChat aparece na tela. Abra por ele e entre com a sua conta do chat.',
    },
  ],
  android: [
    {
      icon: 'i-lucide-ellipsis-vertical',
      title: 'Toque nos três pontinhos',
      text: 'No Chrome, ficam no canto de cima, à direita.',
    },
    {
      icon: 'i-lucide-download',
      title: 'Escolha Instalar app',
      text: 'Em alguns celulares aparece como Adicionar à tela inicial.',
    },
    {
      icon: 'i-lucide-check',
      title: 'Confirme em Instalar',
      text: 'O ícone do RottaChat aparece junto dos outros aplicativos.',
    },
  ],
};

const { uiSettings, updateUISettings } = useUISettings();
const currentUser = useMapGetter('getCurrentUser');
const device = deviceOf(window.navigator);
const inside = isInstalled();
const isStuck = isInsideAnotherApp(window.navigator.userAgent);
const phone = ref(device === 'android' ? 'android' : 'iphone');
const steps = computed(() => STEPS[phone.value]);
const address = window.location.host;
const qr = ref('');
const busy = ref('');
const note = ref(null);

const mode = computed(() =>
  uiSettings.value?.[PUSH_KEY] === 'all' ? 'all' : 'person'
);
const title = inside ? 'Avisos do app' : 'Instalar o app';
const here = device === 'computer' ? 'neste computador' : 'neste celular';
// iPhone only has notices inside the installed app.
const needsInstall = device === 'iphone' && !inside;

onMounted(async () => {
  readNotices();
  if (device !== 'computer') return;
  qr.value = await QRCode.toDataURL(`${window.location.origin}/app`, {
    width: 384,
    margin: 1,
    color: { dark: '#0b1f3aff', light: '#ffffffff' },
  }).catch(() => '');
});

const run = async (name, action) => {
  if (busy.value) return;
  busy.value = name;
  note.value = null;
  try {
    note.value = (await action()) || null;
  } catch {
    note.value = {
      tone: 'bad',
      text: 'Não deu certo agora. Confira a internet e tente de novo.',
    };
  } finally {
    busy.value = '';
  }
};
const turnOn = () =>
  run('on', async () => {
    const state = await turnOnNotices(currentUser.value?.id);
    if (state !== 'off') return null;
    return {
      tone: 'bad',
      text: 'Você fechou a pergunta sem permitir. Toque de novo e escolha Permitir.',
    };
  });
const turnOff = () => run('off', () => turnOffNotices().then(() => null));
const sendTest = () =>
  run('test', async () => {
    await RottaPushAPI.test(await noticeAddress());
    return {
      tone: 'good',
      text: 'Aviso enviado. Ele deve aparecer em poucos segundos.',
    };
  });
const choose = key => updateUISettings({ [PUSH_KEY]: key });
</script>

<template>
  <RottaWindow
    :label="title"
    :pill="title"
    :width="600"
    :height="720"
    :min-width="380"
    :pill-slot="4"
    storage-key="rotta_app_window"
    @close="closePhoneApp"
  >
    <template #center>
      <strong class="pa__title">{{ title }}</strong>
    </template>
    <template #pill-icon>
      <span class="i-lucide-smartphone size-4" />
    </template>

    <div class="pa">
      <header class="pa__hero">
        <img :src="ICON" alt="" width="72" height="72" />
        <div>
          <h2>RottaChat no celular</h2>
          <p v-if="inside">O app já está instalado {{ here }}.</p>
          <p v-else>
            O mesmo chat, em tela cheia, com ícone próprio e avisos. As
            novidades chegam sozinhas.
          </p>
        </div>
      </header>

      <section v-if="!inside" aria-label="Como instalar">
        <div v-if="device === 'computer'" class="pa__card pa__qr">
          <img v-if="qr" :src="qr" alt="Código para abrir no celular" />
          <div>
            <h3>Abra no celular</h3>
            <p>
              Aponte a câmera para o código, ou digite <b>{{ address }}</b> no
              navegador. Depois siga os passos abaixo.
            </p>
            <button
              v-if="phoneApp.canPrompt"
              type="button"
              class="fin-btn"
              :disabled="Boolean(busy)"
              @click="run('install', () => install().then(() => null))"
            >
              <span class="i-lucide-monitor-down size-4" aria-hidden="true" />
              Instalar neste computador
            </button>
          </div>
        </div>

        <p v-if="isStuck" class="pa__note is-bad" role="status">
          Esta tela abriu dentro de outro aplicativo. Abra
          <b>{{ address }}</b> no
          {{ device === 'iphone' ? 'Safari' : 'Chrome' }} para instalar.
        </p>

        <div
          v-if="device === 'computer'"
          class="pa__tabs"
          role="group"
          aria-label="Qual celular"
        >
          <button
            v-for="[key, name] in [
              ['iphone', 'iPhone'],
              ['android', 'Android'],
            ]"
            :key="key"
            type="button"
            :class="{ 'is-on': phone === key }"
            :aria-pressed="phone === key"
            @click="phone = key"
          >
            {{ name }}
          </button>
        </div>

        <p v-if="phoneApp.installed" class="pa__note is-good" role="status">
          Instalado. Abra o RottaChat pelo ícone novo para continuar.
        </p>
        <button
          v-else-if="device === 'android' && phoneApp.canPrompt"
          type="button"
          class="fin-btn is-main pa__big"
          :disabled="Boolean(busy)"
          @click="run('install', () => install().then(() => null))"
        >
          <span class="i-lucide-download size-4" aria-hidden="true" />
          Instalar agora
        </button>
        <ol v-else class="pa__card pa__steps">
          <li v-for="(step, index) in steps" :key="step.title">
            <span class="pa__icon" aria-hidden="true">
              <span :class="step.icon" class="size-5" />
            </span>
            <div>
              <strong>{{ index + 1 }}. {{ step.title }}</strong>
              <p>{{ step.text }}</p>
            </div>
          </li>
        </ol>
      </section>

      <section
        v-if="
          device === 'iphone' || (device === 'computer' && phone === 'iphone')
        "
        aria-label="Trocar o ícone antigo"
        data-testid="rotta-app-new-icon"
      >
        <h3 class="pa__head">Já tinha o chat no iPhone?</h3>
        <div class="pa__card">
          <p class="pa__line">
            O iPhone guarda o ícone do dia em que foi instalado. Para trocar,
            segure o ícone antigo, toque em <b>Remover App</b> e adicione de
            novo pelo Safari. Nenhuma conversa se perde. Depois, entre com a sua
            conta e ligue os avisos outra vez.
          </p>
        </div>
      </section>

      <section aria-label="Avisos">
        <h3 class="pa__head">Avisos de mensagem</h3>
        <div class="pa__card">
          <p v-if="needsInstall" class="pa__line">
            No iPhone os avisos só funcionam no app instalado. Instale, abra
            pelo ícone e ligue por lá, em <b>Avisos do app</b>.
          </p>
          <p v-else-if="phoneApp.notices === 'unsupported'" class="pa__line">
            Este navegador não recebe avisos. Use o Chrome no Android, ou o app
            instalado no iPhone com iOS 16.4 ou mais novo.
          </p>
          <p v-else-if="phoneApp.notices === 'denied'" class="pa__line">
            Os avisos estão bloqueados {{ here }}.
            <template v-if="device === 'iphone'">
              Abra Ajustes, Notificações, RottaChat, e ligue Permitir
              Notificações.
            </template>
            <template v-else-if="device === 'android' && inside">
              Segure o ícone do RottaChat, toque em Informações do app,
              Notificações, e permita.
            </template>
            <template v-else>
              Abra as configurações deste site no navegador, libere
              Notificações, e volte aqui.
            </template>
          </p>
          <div v-else class="pa__switch">
            <span
              class="pa__state"
              :class="{ 'is-on': phoneApp.notices === 'on' }"
              aria-hidden="true"
            >
              <span
                class="size-5"
                :class="
                  phoneApp.notices === 'on'
                    ? 'i-lucide-bell-ring'
                    : 'i-lucide-bell-off'
                "
              />
            </span>
            <div>
              <strong>
                {{
                  phoneApp.notices === 'on'
                    ? 'Avisos ligados'
                    : 'Avisos desligados'
                }}
              </strong>
              <p>Vale só {{ here }}.</p>
            </div>
            <button
              v-if="phoneApp.notices === 'on'"
              type="button"
              class="fin-btn"
              :disabled="Boolean(busy)"
              @click="turnOff"
            >
              Desligar
            </button>
            <button
              v-else
              type="button"
              class="fin-btn is-main"
              :disabled="Boolean(busy)"
              @click="turnOn"
            >
              {{ busy === 'on' ? 'Ligando…' : 'Ligar avisos' }}
            </button>
          </div>

          <template v-if="phoneApp.notices === 'on' && !needsInstall">
            <div class="pa__modes" role="radiogroup" aria-label="Quando avisar">
              <button
                v-for="item in MODES"
                :key="item.key"
                type="button"
                role="radio"
                :aria-checked="mode === item.key"
                @click="choose(item.key)"
              >
                <span class="pa__dot" aria-hidden="true" />
                <span>
                  <strong>{{ item.name }}</strong>
                  <small>{{ item.text }}</small>
                </span>
              </button>
            </div>
            <div class="pa__test">
              <button
                type="button"
                class="fin-btn is-soft"
                :disabled="Boolean(busy)"
                @click="sendTest"
              >
                <span class="i-lucide-send size-3.5" aria-hidden="true" />
                {{ busy === 'test' ? 'Enviando…' : 'Enviar um aviso de teste' }}
              </button>
            </div>
          </template>
        </div>
        <p
          v-if="note"
          class="pa__note"
          :class="`is-${note.tone}`"
          role="status"
        >
          {{ note.text }}
        </p>
      </section>
    </div>
  </RottaWindow>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.pa {
  display: flex;
  flex-direction: column;
  gap: 1.375rem;
  padding: 0.25rem 0.5rem 1rem;
}

.pa__title {
  font-size: 0.9375rem;
  font-weight: 650;
}

.pa p {
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.pa h3 {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 650;
}

.pa__head {
  padding: 0 0.25rem 0.5rem;
}

.pa__hero {
  display: flex;
  gap: 1rem;
  align-items: center;
  padding: 0.25rem;
}

.pa__hero img {
  flex: 0 0 auto;
  filter: drop-shadow(0 6px 12px rgb(11 31 58 / 0.28));
}

.pa__hero h2 {
  margin: 0 0 0.25rem;
  font-size: 1.375rem;
  font-weight: 700;
  letter-spacing: -0.015em;
}

.pa__card {
  padding: 0;
  margin: 0;
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.pa__qr {
  display: flex;
  gap: 1rem;
  align-items: center;
  padding: 1rem;
}

.pa__qr img {
  flex: 0 0 auto;
  width: 9rem;
  height: 9rem;
  border-radius: 0.75rem;
}

.pa__qr p {
  margin: 0.25rem 0 0.75rem;
  overflow-wrap: anywhere;
}

.pa__tabs {
  display: flex;
  gap: 0.125rem;
  padding: 0.1875rem;
  margin: 1rem 0 0.625rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.pa__tabs button {
  flex: 1 1 0;
  min-height: 2rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
}

.pa__tabs .is-on {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow: 0 1px 3px rgb(30 20 10 / 0.16);
}

.pa__steps {
  list-style: none;
}

.pa__steps li,
.pa__switch,
.pa__modes button {
  display: flex;
  gap: 0.875rem;
  align-items: center;
  padding: 0.875rem 1rem;
}

.pa__steps li + li,
.pa__modes button,
.pa__test {
  border-top: 0.5px solid var(--f-line);
}

.pa__steps strong,
.pa__switch strong,
.pa__modes strong {
  display: block;
  font-size: 0.9375rem;
  font-weight: 600;
}

.pa__icon,
.pa__state {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 0.6875rem;
}

.pa__state {
  color: var(--f-ink-2);
  background: var(--f-field);
}

.pa__state.is-on {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.pa__switch > div {
  flex: 1 1 auto;
  min-width: 0;
}

.pa__line {
  padding: 0.875rem 1rem;
}

.pa__modes button {
  width: 100%;
  color: inherit;
  text-align: start;
  background: transparent;
  border-inline: 0;
  border-bottom: 0;
  border-radius: 0;
}

.pa__modes small {
  display: block;
  margin-top: 0.125rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.pa__dot {
  flex: 0 0 auto;
  width: 1.25rem;
  height: 1.25rem;
  border: 1.5px solid var(--f-ink-3);
  border-radius: 999px;
}

[aria-checked='true'] .pa__dot {
  border: 0.375rem solid var(--rotta-accent-bottom, #a45730);
}

.pa__test {
  padding: 0.75rem 1rem;
}

.pa__big {
  width: 100%;
  min-height: 3rem !important;
  font-size: 1rem !important;
}

.pa .pa__note {
  padding: 0.625rem 0.875rem;
  margin: 0.625rem 0;
  font-weight: 500;
  border-radius: 0.75rem;
}

.pa .pa__note.is-good {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.pa .pa__note.is-bad {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

@media (max-width: 720px) {
  .pa .fin-btn {
    min-height: 2.75rem;
  }

  .pa__tabs button {
    min-height: 2.75rem;
  }
}

@container (max-width: 25rem) {
  .pa__qr {
    flex-direction: column;
    text-align: center;
  }
}
</style>

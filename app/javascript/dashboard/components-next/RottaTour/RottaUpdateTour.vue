<script setup>
// Tutorial obrigatório da atualização macOS 26 (temporário, ver tourConfig.js).
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { RTOUR_KEY } from './tourConfig';

const MIN_READ_MS = 1200;

const textEq = (el, words) =>
  words.includes((el.textContent || '').trim().toLowerCase());

const visible = el => {
  if (!el) return null;
  const r = el.getBoundingClientRect();
  if (r.width < 4 || r.height < 4) return null;
  if (r.bottom < 0 || r.right < 0) return null;
  if (r.top > window.innerHeight || r.left > window.innerWidth) return null;
  return el;
};

const find = {
  sidebar: () =>
    visible(document.querySelector('.rotta-nav-item')?.closest('nav')),
  list: () => visible(document.querySelector('.conversations-list')),
  inventory: () =>
    visible(
      [
        ...document.querySelectorAll('.rotta-conversation-header button'),
      ].find(b => textEq(b, ['inventário', 'inventario']))
    ),
  mic: () =>
    visible(
      document.querySelector('.rotta-mic-send') ||
        document.querySelector('.reply-box')
    ),
  audio: () => {
    const list = document.querySelector('.rotta-message-list');
    const box = list?.getBoundingClientRect();
    const chips = [...document.querySelectorAll('.rotta-audio')].reverse();
    const inView = chips.find(c => {
      const r = c.getBoundingClientRect();
      return box && r.top >= box.top && r.bottom <= box.bottom && r.width > 4;
    });
    return visible(inView || list);
  },
  thread: () => visible(document.querySelector('.rotta-message-list')),
  driver: () => {
    const input = [...document.querySelectorAll('input')].find(
      i => i.placeholder === 'R$ 1.800,00'
    );
    const label = input?.closest('label');
    if (label) label.scrollIntoView({ block: 'center', behavior: 'auto' });
    return visible(label);
  },
};

const STEPS = [
  {
    title: 'O chat ficou novo',
    body: 'Em cerca de 1 minuto mostramos tudo o que mudou. Leia cada passo e clique em Próximo. Você só faz isso uma vez.',
    icon: 'i-lucide-sparkles',
  },
  {
    target: 'sidebar',
    title: 'Menu lateral',
    body: 'O item aberto agora fica em terracota, e o menu ganhou fundo cor de areia. As etapas (Orçamentos, Caio Atenção, Clientes Fechados…) continuam no mesmo lugar.',
  },
  {
    target: 'list',
    title: 'Lista de clientes',
    body: 'A conversa aberta fica marcada em terracota suave. Passe o mouse em um cliente para ver a coleta (verde) e a entrega (vermelho).',
  },
  {
    target: 'inventory',
    title: 'Inventário pelo chat',
    body: 'Clique em Inventário para abrir a janela do motorista. Arraste a CNH, o documento do veículo e a ANTT, digite o WhatsApp do motorista e o hub preenche tudo sozinho.',
    fallback:
      'Ele fica no topo da conversa de quem tem a etiqueta Clientes Fechados, ao lado de Contrato e OS.',
  },
  {
    title: 'Botões da janela',
    body: 'As janelas novas têm três botões no canto, cada um com o seu símbolo:',
    lights: true,
    after:
      'Para mudar a janela de lugar, arraste pela barra de cima. Clicar fora não fecha nada, para você não perder o que preencheu.',
  },
  {
    target: 'mic',
    title: 'Áudio igual ao WhatsApp',
    body: 'Com o campo de resposta vazio, este botão grava um áudio. Durante a gravação:',
    list: [
      ['i-lucide-trash-2', 'apaga a gravação'],
      ['i-lucide-pause', 'pausa; depois dá para continuar gravando'],
      ['i-lucide-play', 'ouve antes de enviar'],
      ['i-lucide-send-horizontal', 'envia o áudio'],
    ],
    after: 'No teclado: Enter envia e Esc apaga.',
  },
  {
    target: 'audio',
    title: 'Ouvir os áudios',
    body: 'No player do áudio:',
    list: [
      ['i-lucide-play', 'toca e pausa; clique na onda para pular'],
      ['i-lucide-gauge', 'velocidade 1×, 1,5× e 2×'],
      ['i-lucide-arrow-left-right', 'setas do teclado voltam ou avançam 5 s'],
      ['i-lucide-circle-dot', 'o ponto marca áudio do cliente ainda não ouvido'],
    ],
    after: 'Quando um áudio termina, o seguinte do mesmo cliente toca sozinho.',
  },
  {
    target: 'thread',
    title: 'Responder e reagir',
    body: 'Passe o mouse em um balão: a setinha no canto dele abre Responder, Reagir, Copiar e Encaminhar. No celular, arraste o balão para a direita para responder. As reações, nossas e do cliente, aparecem como bolinha embaixo do balão.',
    after:
      'Clique na citação de uma resposta para ir direto à mensagem original.',
  },
  {
    target: 'thread',
    title: 'Fotos, PDF e vídeos',
    body: 'Várias fotos juntas viram um álbum. Clique para abrir em tela cheia: setas passam as fotos, o clique dá zoom, e há botões para girar e baixar. O PDF abre num leitor dentro do chat, com o número de páginas.',
  },
  {
    target: 'driver',
    title: 'Valor do motorista',
    body: 'No perfil do cliente, anote o valor fechado com o motorista. Ele fica só no chat: não vai para o contrato nem para o inventário.',
    fallback:
      'Abra o perfil do cliente pelo ícone de contato, no canto superior direito da conversa.',
  },
  {
    title: 'Pronto!',
    body: 'Você já conhece todas as novidades. Este tutorial não aparece de novo.',
    icon: 'i-lucide-circle-check',
    last: true,
  },
];

const route = useRoute();
const { updateUISettings } = useUISettings();

const index = ref(0);
const rect = ref(null);
const ready = ref(false);
const canAdvance = ref(false);
const nextRef = ref(null);
const cardRef = ref(null);
const cardSize = ref({ w: 360, h: 220 });
const viewport = ref({ w: window.innerWidth, h: window.innerHeight });
const done = ref(false);

const step = computed(() => STEPS[index.value]);
const onConversation = computed(() =>
  /\/conversations\/\d+/.test(route.fullPath)
);
const isMobile = computed(() => viewport.value.w < 640);
const total = STEPS.length;

let raf = 0;
let readTimer = 0;
let targetEl = null;

const resolveTarget = () => {
  const key = step.value.target;
  targetEl = key ? find[key]?.() || null : null;
};

const track = () => {
  viewport.value = { w: window.innerWidth, h: window.innerHeight };
  if (targetEl && !targetEl.isConnected) resolveTarget();
  const r = targetEl?.getBoundingClientRect();
  rect.value = r && r.width > 4 ? r : null;
  if (cardRef.value) {
    const c = cardRef.value.getBoundingClientRect();
    if (
      Math.abs(c.width - cardSize.value.w) > 1 ||
      Math.abs(c.height - cardSize.value.h) > 1
    )
      cardSize.value = { w: c.width, h: c.height };
  }
  raf = requestAnimationFrame(track);
};

const PAD = 8;
const spot = computed(() => {
  const r = rect.value;
  if (!r) return null;
  const vw = viewport.value.w;
  const vh = viewport.value.h;
  const top = Math.max(4, r.top - PAD);
  const left = Math.max(4, r.left - PAD);
  const bottom = Math.min(vh - 4, r.bottom + PAD);
  const right = Math.min(vw - 4, r.right + PAD);
  return { top, left, width: right - left, height: bottom - top };
});

const GAP = 54;
const placement = computed(() => {
  const s = spot.value;
  const vw = viewport.value.w;
  const vh = viewport.value.h;
  const { w, h } = cardSize.value;
  const clamp = (v, min, max) => Math.min(Math.max(v, min), max);

  if (!s) {
    return {
      side: 'center',
      card: { left: (vw - w) / 2, top: Math.max(16, (vh - h) / 2) },
    };
  }
  if (isMobile.value) {
    const below = s.top + s.height / 2 < vh / 2;
    const top = below ? vh - h - 16 : 16;
    return {
      side: below ? 'bottom' : 'top',
      card: { left: 12, top },
      arrow: {
        x: clamp(s.left + s.width / 2, 24, vw - 24),
        y: below
          ? clamp(s.top + s.height + 24, s.top + s.height + 20, top - 22)
          : clamp(s.top - 24, top + h + 22, s.top - 20),
        dir: below ? 'up' : 'down',
      },
    };
  }
  const midY = clamp(s.top + s.height / 2 - h / 2, 16, vh - h - 16);
  const midX = clamp(s.left + s.width / 2 - w / 2, 16, vw - w - 16);
  const options = [
    {
      side: 'right',
      fits: s.left + s.width + GAP + w + 16 < vw,
      card: { left: s.left + s.width + GAP, top: midY },
      arrow: {
        x: s.left + s.width + GAP / 2,
        y: clamp(s.top + s.height / 2, midY + 24, midY + h - 24),
        dir: 'left',
      },
    },
    {
      side: 'left',
      fits: s.left - GAP - w - 16 > 0,
      card: { left: s.left - GAP - w, top: midY },
      arrow: {
        x: s.left - GAP / 2,
        y: clamp(s.top + s.height / 2, midY + 24, midY + h - 24),
        dir: 'right',
      },
    },
    {
      side: 'bottom',
      fits: s.top + s.height + GAP + h + 16 < vh,
      card: { left: midX, top: s.top + s.height + GAP },
      arrow: {
        x: clamp(s.left + s.width / 2, midX + 24, midX + w - 24),
        y: s.top + s.height + GAP / 2,
        dir: 'up',
      },
    },
    {
      side: 'top',
      fits: s.top - GAP - h - 16 > 0,
      card: { left: midX, top: s.top - GAP - h },
      arrow: {
        x: clamp(s.left + s.width / 2, midX + 24, midX + w - 24),
        y: s.top - GAP / 2,
        dir: 'down',
      },
    },
  ];
  // Alvo grande (lista, conversa): cartão por dentro, perto da borda.
  const pick = options.find(o => o.fits);
  if (pick) return pick;
  return {
    side: 'inside',
    card: { left: midX, top: clamp(s.top + 24, 16, vh - h - 16) },
  };
});

const arrowIcon = computed(
  () =>
    ({
      left: 'i-lucide-arrow-left',
      right: 'i-lucide-arrow-right',
      up: 'i-lucide-arrow-up',
      down: 'i-lucide-arrow-down',
    })[placement.value.arrow?.dir] || ''
);

const showFallback = computed(
  () => step.value.target && !rect.value && step.value.fallback
);

const startStep = async () => {
  canAdvance.value = false;
  clearTimeout(readTimer);
  readTimer = setTimeout(() => {
    canAdvance.value = true;
  }, MIN_READ_MS);
  resolveTarget();
  await nextTick();
  nextRef.value?.focus({ preventScroll: true });
};

const next = () => {
  if (!canAdvance.value) return;
  if (step.value.last) {
    done.value = true;
    try {
      localStorage.setItem(RTOUR_KEY, '1');
    } catch (e) {
      // sem localStorage: a configuração do usuário basta
    }
    updateUISettings({ [RTOUR_KEY]: true });
    return;
  }
  index.value += 1;
};
const back = () => {
  if (index.value > 0) index.value -= 1;
};

const onKey = e => {
  if (!ready.value || done.value) return;
  if (e.key === 'Escape') {
    e.preventDefault();
    e.stopPropagation();
  } else if (e.key === 'Enter' || e.key === 'ArrowRight') {
    e.preventDefault();
    e.stopPropagation();
    next();
  } else if (e.key === 'ArrowLeft') {
    e.preventDefault();
    e.stopPropagation();
    back();
  } else if (e.key === 'Tab') {
    // mantém o foco dentro do cartão
    const items = cardRef.value?.querySelectorAll('button:not([disabled])');
    if (!items?.length) return;
    const first = items[0];
    const last = items[items.length - 1];
    if (e.shiftKey && document.activeElement === first) {
      e.preventDefault();
      last.focus();
    } else if (!e.shiftKey && document.activeElement === last) {
      e.preventDefault();
      first.focus();
    }
  }
};

watch(index, startStep);
watch(onConversation, on => {
  if (on && !ready.value) {
    ready.value = true;
    startStep();
  }
});

onMounted(() => {
  try {
    if (localStorage.getItem(RTOUR_KEY)) {
      done.value = true;
      updateUISettings({ [RTOUR_KEY]: true });
      return;
    }
  } catch (e) {
    // segue sem localStorage
  }
  document.addEventListener('keydown', onKey, true);
  raf = requestAnimationFrame(track);
  if (onConversation.value) {
    // dá tempo da conversa terminar de montar
    setTimeout(() => {
      ready.value = true;
      startStep();
    }, 900);
  }
});

onBeforeUnmount(() => {
  cancelAnimationFrame(raf);
  clearTimeout(readTimer);
  document.removeEventListener('keydown', onKey, true);
});
</script>

<template>
  <Teleport to="body">
    <div
      v-if="ready && !done"
      class="rtour"
      role="dialog"
      aria-modal="true"
      aria-labelledby="rtour-title"
      @click.stop
      @pointerdown.stop
    >
      <div v-if="!spot" class="rtour-scrim" />
      <div
        v-else
        class="rtour-spot"
        :style="{
          top: `${spot.top}px`,
          left: `${spot.left}px`,
          width: `${spot.width}px`,
          height: `${spot.height}px`,
        }"
      />

      <span
        v-if="spot && placement.arrow"
        class="rtour-arrow"
        :class="`is-${placement.arrow.dir}`"
        :style="{
          left: `${placement.arrow.x}px`,
          top: `${placement.arrow.y}px`,
        }"
        aria-hidden="true"
      >
        <span :class="arrowIcon" class="size-5" />
      </span>

      <section
        ref="cardRef"
        class="rtour-card"
        :class="{ 'is-mobile': isMobile, 'is-center': !spot }"
        :style="{
          left: `${placement.card.left}px`,
          top: `${placement.card.top}px`,
        }"
      >
        <header class="rtour-head">
          <span v-if="step.icon" :class="step.icon" class="rtour-badge" />
          <p class="rtour-count">{{ index + 1 }} de {{ total }}</p>
        </header>
        <h2 id="rtour-title" class="rtour-title" aria-live="polite">
          {{ step.title }}
        </h2>
        <p class="rtour-body">{{ step.body }}</p>

        <ul v-if="step.lights" class="rtour-list">
          <li>
            <span class="rtour-light is-red"><i>×</i></span>
            <span><b>Vermelho</b> fecha (pergunta antes de descartar)</span>
          </li>
          <li>
            <span class="rtour-light is-yellow"><i>−</i></span>
            <span
              ><b>Amarelo</b> minimiza para uma pílula no rodapé; clique nela
              para voltar</span
            >
          </li>
          <li>
            <span class="rtour-light is-green"><i>+</i></span>
            <span><b>Verde</b> amplia a janela</span>
          </li>
        </ul>
        <ul v-if="step.list" class="rtour-list">
          <li v-for="[icon, text] in step.list" :key="text">
            <span class="rtour-ico"><span :class="icon" class="size-3.5" /></span>
            <span>{{ text }}</span>
          </li>
        </ul>
        <p v-if="step.after" class="rtour-body">{{ step.after }}</p>
        <p v-if="showFallback" class="rtour-hint">
          <span class="i-lucide-info size-3.5 shrink-0" />
          {{ step.fallback }}
        </p>

        <footer class="rtour-foot">
          <div class="rtour-dots" aria-hidden="true">
            <span
              v-for="n in total"
              :key="n"
              :class="{ on: n - 1 === index, past: n - 1 < index }"
            />
          </div>
          <button
            v-if="index > 0"
            type="button"
            class="rtour-btn is-ghost"
            @click="back"
          >
            Voltar
          </button>
          <button
            ref="nextRef"
            type="button"
            class="rtour-btn is-primary"
            :class="{ 'is-waiting': !canAdvance }"
            :aria-disabled="!canAdvance"
            @click="next"
          >
            <span class="rtour-fill" />
            <span class="rtour-label">{{
              step.last ? 'Concluir' : 'Próximo'
            }}</span>
          </button>
        </footer>
      </section>
    </div>
  </Teleport>
</template>

<style scoped>
.rtour {
  position: fixed;
  inset: 0;
  z-index: 10000;
  font-family: var(--mac-font, inherit);
}
.rtour-scrim {
  position: absolute;
  inset: 0;
  background: rgb(0 0 0 / 0.42);
  animation: rtour-fade 200ms ease-out;
}
.rtour-spot {
  position: absolute;
  border-radius: 12px;
  box-shadow:
    0 0 0 2px rgb(var(--blue-9) / 0.9),
    0 0 0 9999px rgb(0 0 0 / 0.42);
  transition:
    top 260ms var(--mac-ease, ease),
    left 260ms var(--mac-ease, ease),
    width 260ms var(--mac-ease, ease),
    height 260ms var(--mac-ease, ease);
  pointer-events: none;
}
.rtour-spot::after {
  content: '';
  position: absolute;
  inset: -2px;
  border-radius: inherit;
  box-shadow: 0 0 0 0 rgb(var(--blue-9) / 0.45);
  animation: rtour-ring 1.8s ease-out infinite;
}
.rtour-arrow {
  position: absolute;
  display: grid;
  place-items: center;
  width: 34px;
  height: 34px;
  margin: -17px 0 0 -17px;
  border-radius: 999px;
  color: #fff;
  background: rgb(var(--blue-9));
  box-shadow: 0 6px 18px rgb(0 0 0 / 0.25);
  pointer-events: none;
}
.rtour-arrow.is-left {
  animation: rtour-nudge-x 1.1s ease-in-out infinite;
  --dx: -5px;
}
.rtour-arrow.is-right {
  animation: rtour-nudge-x 1.1s ease-in-out infinite;
  --dx: 5px;
}
.rtour-arrow.is-up {
  animation: rtour-nudge-y 1.1s ease-in-out infinite;
  --dy: -5px;
}
.rtour-arrow.is-down {
  animation: rtour-nudge-y 1.1s ease-in-out infinite;
  --dy: 5px;
}
.rtour-card {
  position: absolute;
  width: 360px;
  max-width: calc(100vw - 24px);
  max-height: calc(100vh - 32px);
  overflow: auto;
  padding: 18px 18px 14px;
  border-radius: 18px;
  color: rgb(var(--slate-12));
  background: var(--mac-glass-strong, rgb(var(--solid-1)));
  backdrop-filter: blur(24px) saturate(140%);
  -webkit-backdrop-filter: blur(24px) saturate(140%);
  border: 1px solid var(--mac-hairline, rgb(0 0 0 / 0.08));
  box-shadow: var(--mac-shadow-pop, 0 18px 48px rgb(0 0 0 / 0.18));
  transition:
    top 260ms var(--mac-ease, ease),
    left 260ms var(--mac-ease, ease);
  animation: rtour-in 220ms var(--mac-ease, ease-out);
}
.rtour-card.is-mobile {
  width: auto;
  right: 12px;
}
.rtour-card.is-center {
  width: 400px;
}
.rtour-head {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 6px;
}
.rtour-badge {
  width: 18px;
  height: 18px;
  color: rgb(var(--blue-11));
}
.rtour-count {
  margin: 0;
  font-size: 11px;
  font-weight: 600;
  color: rgb(var(--slate-10));
}
.rtour-title {
  margin: 0 0 6px;
  font-size: 17px;
  font-weight: 650;
  letter-spacing: -0.01em;
  line-height: 1.25;
}
.rtour-body {
  margin: 0 0 8px;
  font-size: 13.5px;
  line-height: 1.5;
  color: rgb(var(--slate-11));
}
.rtour-list {
  display: grid;
  gap: 7px;
  margin: 2px 0 10px;
  padding: 0;
  list-style: none;
  font-size: 13px;
  line-height: 1.4;
  color: rgb(var(--slate-12));
}
.rtour-list li {
  display: flex;
  align-items: center;
  gap: 10px;
}
.rtour-ico {
  display: grid;
  flex: none;
  place-items: center;
  width: 24px;
  height: 24px;
  border-radius: 7px;
  color: rgb(var(--blue-11));
  background: rgb(var(--blue-3));
}
.rtour-light {
  display: grid;
  flex: none;
  place-items: center;
  width: 18px;
  height: 18px;
  border-radius: 999px;
  color: rgb(0 0 0 / 0.55);
  font-size: 13px;
  font-style: normal;
  font-weight: 700;
  line-height: 1;
}
.rtour-light i {
  font-style: normal;
}
.rtour-light.is-red {
  background: #ec6a5e;
}
.rtour-light.is-yellow {
  background: #f4bf4f;
}
.rtour-light.is-green {
  background: #61c554;
}
.rtour-hint {
  display: flex;
  gap: 6px;
  margin: 0 0 8px;
  padding: 8px 10px;
  border-radius: 10px;
  font-size: 12.5px;
  line-height: 1.45;
  color: rgb(var(--slate-11));
  background: rgb(var(--slate-3));
}
.rtour-foot {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 6px;
}
.rtour-dots {
  display: flex;
  flex: 1;
  gap: 4px;
}
.rtour-dots span {
  width: 6px;
  height: 6px;
  border-radius: 999px;
  background: rgb(var(--slate-6));
  transition:
    width 200ms ease,
    background 200ms ease;
}
.rtour-dots span.past {
  background: rgb(var(--blue-7));
}
.rtour-dots span.on {
  width: 16px;
  background: rgb(var(--blue-9));
}
.rtour-btn {
  position: relative;
  overflow: hidden;
  height: 32px;
  padding: 0 14px;
  border: 0;
  border-radius: 9px;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
  transition:
    filter 120ms ease,
    background 120ms ease;
}
.rtour-btn:active {
  filter: brightness(0.92);
}
.rtour-btn:focus-visible {
  outline: 2px solid rgb(var(--blue-9) / 0.6);
  outline-offset: 2px;
}
.rtour-btn.is-ghost {
  color: rgb(var(--slate-11));
  background: transparent;
}
.rtour-btn.is-ghost:hover {
  background: rgb(var(--slate-3));
}
.rtour-btn.is-primary {
  min-width: 96px;
  color: #fff;
  background: rgb(var(--blue-9));
}
.rtour-btn.is-primary.is-waiting {
  cursor: default;
  background: rgb(var(--blue-9) / 0.55);
}
.rtour-fill {
  position: absolute;
  inset: 0;
  background: rgb(var(--blue-9));
  transform-origin: left;
}
.rtour-label {
  position: relative;
}
.rtour-btn.is-waiting .rtour-fill {
  animation: rtour-fill 1200ms linear forwards;
}
@keyframes rtour-fill {
  from {
    transform: scaleX(0);
  }
  to {
    transform: scaleX(1);
  }
}
@keyframes rtour-in {
  from {
    opacity: 0;
    transform: translateY(6px) scale(0.98);
  }
}
@keyframes rtour-fade {
  from {
    opacity: 0;
  }
}
@keyframes rtour-ring {
  0% {
    box-shadow: 0 0 0 0 rgb(var(--blue-9) / 0.45);
  }
  100% {
    box-shadow: 0 0 0 12px rgb(var(--blue-9) / 0);
  }
}
@keyframes rtour-nudge-x {
  50% {
    transform: translateX(var(--dx));
  }
}
@keyframes rtour-nudge-y {
  50% {
    transform: translateY(var(--dy));
  }
}
@media (prefers-reduced-motion: reduce) {
  .rtour-arrow,
  .rtour-spot::after,
  .rtour-card {
    animation: none;
  }
  .rtour-spot,
  .rtour-card {
    transition: none;
  }
}
</style>

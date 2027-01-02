import { teamWindow } from 'dashboard/helper/rottaTeam';

// "Novidades": what everybody has to read after an update, be it something new
// (a guided tour) or only a fix (one or two cards), in the words of who uses it.
//
// For each update:
//   1. add its id here, always starting with the date: they are read in order;
//   2. add its steps to release.js under the same id. They show the change on
//      the screen: a `target` on a page, or a `demo` of the real component with
//      an invented client (NewsStage.vue). Text alone is for what has no place;
//   3. add its line to releaseInfo.js, for the list of "Novidades".
// They stay here after everybody has finished: "Novidades", at the end of the
// menu, keeps them all. Who missed two updates sees both. The steps are only
// loaded while there is something new or when the person opens the list.
export const RELEASES = [
  '2026-12-23-calendario',
  '2026-12-24-ajustes',
  '2026-12-24-relatos',
  '2026-12-24-vencimento',
  '2026-12-24-voz-da-isabela',
  '2026-12-24b-alerta',
  '2026-12-24e-avisos',
  '2026-12-24f-orcamentos',
  '2026-12-24g-mudanca-futura',
  '2026-12-24h-novidades',
  '2026-12-24i-atencao',
  '2026-12-24j-ajustes',
  '2026-12-25a-avisos',
  '2026-12-25b-grupo',
  '2026-12-25c-arquivados',
  '2026-12-25d-motorista',
  '2026-12-26a-preco',
  '2026-12-26b-tutorial',
  '2026-12-26c-motorista',
  '2026-12-26d-fechamento',
  '2026-12-26e-equipe',
  '2026-12-26f-pessoa',
  '2026-12-26g-rapidez',
  '2026-12-26h-cores',
  '2026-12-26i-recusas',
  '2026-12-27a-app',
  '2026-12-27b-video',
  '2026-12-27c-saida',
  '2026-12-27d-grupo',
  '2026-12-27e-menu',
  '2026-12-27f-documentos',
  '2026-12-27g-resolvi',
  '2026-12-27h-total',
  '2026-12-27i-documentos',
  '2026-12-27j-valor',
  '2026-12-27k-confirmar',
  '2026-12-27l-fechando',
  '2026-12-27m-transporte',
  '2026-12-27n-documentos',
  '2026-12-27o-visual',
  '2026-12-27p-avisos',
  '2026-12-27q-salvar',
  '2026-12-27r-audio',
  '2026-12-27s-vinculo',
  '2026-12-27t-rolagem',
  '2026-12-27u-resposta',
  '2026-12-27v-desistiu',
  '2026-12-27w-simulacao',
  '2026-12-28a-etiquetas',
  '2026-12-28b-fechar',
  '2026-12-28c-parar',
  '2026-12-28d-espera',
  '2026-12-28e-contrato',
  '2026-12-28f-sem-contrato',
  '2026-12-28g-concluido',
  '2026-12-28h-parcial',
  '2026-12-28i-servicos',
  '2026-12-28j-motorista',
  '2026-12-29a-continua',
  '2026-12-29b-roteiro',
  '2026-12-29c-parcela',
  '2026-12-29d-comprovantes',
  '2026-12-31-rottachat',
  '2026-12-31b-celular',
  '2027-01-01a-por-fora',
];
export const LAST_RELEASE = RELEASES[RELEASES.length - 1];
export const NEWS_KEY = 'rotta_news_seen';
export const STEP_KEY = 'rotta_news_step';

// Kelvin builds the chat with us and already knows what changed: he can always
// say "já vi", and in Equipe he chooses who else can. Everybody else goes
// through every step once.
const DEVELOPER_ID = 1;
export const isDeveloper = user => user?.id === DEVELOPER_ID;
export const canSkipNews = user => isDeveloper(user) || teamWindow.skipNews;

const read = key => {
  try {
    return window.localStorage.getItem(key);
  } catch {
    return null;
  }
};
export const remember = (key, value) => {
  try {
    if (value === null) window.localStorage.removeItem(key);
    else window.localStorage.setItem(key, value);
  } catch {
    // Without it, the settings saved on the server are enough.
  }
};

// The updates this person has not finished yet, the oldest first.
export const pendingReleases = uiSettings => {
  const seen = String(uiSettings?.[NEWS_KEY] || '');
  return RELEASES.filter(id => id > seen);
};
export const hasNews = uiSettings => pendingReleases(uiSettings).length > 0;

// Refreshing the page goes on from the same step, even when another update
// arrived meanwhile: it comes after what the person was reading.
export const savedStep = (first, total) => {
  const [id, step] = String(read(STEP_KEY) || '').split('|');
  const index = Number(step);
  return id === first && index > 0 && index < total ? index : 0;
};
export const saveStep = (first, index) =>
  remember(STEP_KEY, `${first}|${index}`);

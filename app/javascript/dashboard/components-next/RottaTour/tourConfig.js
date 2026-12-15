// Rotta: tutorial temporário da atualização macOS 26.
// Depois de RTOUR_EXPIRES_AT o tutorial não carrega mais (nem o arquivo dele é
// baixado). A pasta RottaTour inteira e a linha em App.vue saem do código numa
// limpeza agendada logo depois dessa data.
export const RTOUR_KEY = 'rotta_tour_macos26_done';
export const RTOUR_EXPIRES_AT = Date.parse('2026-12-18T23:59:59-03:00');

export const isRottaTourActive = (uiSettings, now = Date.now()) =>
  now < RTOUR_EXPIRES_AT && !uiSettings?.[RTOUR_KEY];

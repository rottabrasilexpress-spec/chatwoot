/* global axios */

// Aba PDF: pede à IA para organizar um orçamento colado fora do padrão.
const RottaQuotePdfAPI = {
  normalize(accountId, text) {
    return axios.post(
      `/api/v1/accounts/${accountId}/rotta_quote_pdf/normalize`,
      { text },
      { timeout: 60000 }
    );
  },
};

export default RottaQuotePdfAPI;

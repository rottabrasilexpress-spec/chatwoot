// The calculator (n8n "CALCULADORA ROTTA BRASIL EXPRESS") signs what it sends to
// the client: new quote, recalculation and discount. On WhatsApp the signature
// is a native quote block on top of the text:
//
//   > 💼 *Setor Financeiro*
//   > Rotta Brasil Express
//
// Only the calculator writes it. Here it becomes the header of the bubble.
export const FINANCE_SECTOR = 'Setor Financeiro';

const SIGNATURE =
  /^\s*>\s*(?:💼\s*)?\*?Setor Financeiro\*?[ \t]*(?:\r?\n>[^\n]*)?(?:\r?\n|$)\s*/u;

/**
 * @param {string} content - text of a message
 * @returns {{ signed: boolean, body: string }} the text without the signature
 */
export const splitFinanceSignature = content => {
  if (typeof content !== 'string' || !SIGNATURE.test(content))
    return { signed: false, body: content };
  return { signed: true, body: content.replace(SIGNATURE, '') };
};

// One line for lists and quoted replies: "Setor Financeiro: Maria, ...".
export const inlineFinanceSignature = content => {
  const { signed, body } = splitFinanceSignature(content);
  return signed ? `${FINANCE_SECTOR}: ${body}` : content;
};

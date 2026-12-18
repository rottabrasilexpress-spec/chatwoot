// Montagem/desmontagem gravadas pela IA antiga como frase ("✅ SIM → painel de
// TV e guarda-roupa", "❌ NÃO móveis já desmontados"): vira Sim/Não + um móvel
// por item, para o perfil mostrar e pedir foto de cada um.
const MARKS = /^(?:[\s\u2705\u274C\u2714\u2716\u2611\u274E•*·-]|\uFE0F)+/u;
const SEP = /^[\s:→>–—-]+/u;

const stripMarks = text =>
  String(text || '')
    .replace(MARKS, '')
    .trim();

export const assemblyVerdict = value => {
  const text = stripMarks(String(value || '').split('\n')[0]);
  if (!text) return { mode: '', reason: '' };
  const no = text.match(/^(?:n[ãa]o\b(?:\s+precisa\b)?|nenhum[a]?\b|nada\b)/i);
  if (no) {
    return {
      mode: 'no',
      reason: text.slice(no[0].length).replace(SEP, '').trim(),
    };
  }
  return { mode: 'yes', reason: '' };
};

// Separa por vírgula, ";" e " e ", mas nunca dentro de parênteses.
const splitSentence = text => {
  const parts = [];
  let depth = 0;
  let current = '';
  const flush = () => {
    if (current.trim()) parts.push(current.trim());
    current = '';
  };
  for (let i = 0; i < text.length; i += 1) {
    const char = text[i];
    if (char === '(') depth += 1;
    if (char === ')') depth = Math.max(0, depth - 1);
    if (!depth && (char === ',' || char === ';')) {
      flush();
    } else if (
      !depth &&
      /^\s+e\s+\D/i.test(text.slice(i, i + 5)) &&
      /\s/.test(char)
    ) {
      flush();
      i += text.slice(i).match(/^\s+e\s+/i)[0].length - 1;
    } else {
      current += char;
    }
  }
  flush();
  return parts;
};
const hasTopLevelComma = text => {
  let depth = 0;
  for (let i = 0; i < text.length; i += 1) {
    if (text[i] === '(') depth += 1;
    else if (text[i] === ')') depth = Math.max(0, depth - 1);
    else if (!depth && text[i] === ',') return true;
  }
  return false;
};

export const assemblyPieces = value => {
  const lines = String(value || '')
    .split('\n')
    .map(line => line.replace(/^[\s•*-]*/, '').trim())
    .filter(Boolean);
  if (!lines.length || assemblyVerdict(value).mode === 'no') return [];
  return lines.flatMap(raw => {
    let line = stripMarks(raw);
    const sim = line.match(/^sim\b/i);
    if (sim) line = line.slice(sim[0].length).replace(SEP, '').trim();
    if (!line || /^n[ãa]o precisa/i.test(line)) return [];
    // Frase da IA ("painel de TV e guarda-roupa"): um móvel por item.
    if (sim || (!/^\[\d+\]/.test(line) && hasTopLevelComma(line))) {
      return splitSentence(line).map(name => ({
        raw,
        line: name.charAt(0).toUpperCase() + name.slice(1),
      }));
    }
    return [{ raw, line }];
  });
};

// Texto curto e educado pedindo a foto de um móvel (o atendente pode editar).
export const photoRequestText = ({ clientName, piece, kind }) => {
  const first = String(clientName || '')
    .trim()
    .split(/\s+/)[0];
  const hello = first ? `Oi, ${first}!` : 'Oi!';
  const action = kind === 'disassembly' ? 'desmontagem' : 'montagem';
  return `${hello} Pra gente organizar a ${action} certinho, consegue me mandar uma foto deste móvel: ${String(piece || 'móvel').trim()}? 📸`;
};

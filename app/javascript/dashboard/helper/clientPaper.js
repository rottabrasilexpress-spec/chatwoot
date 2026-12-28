import { useAlert } from 'dashboard/composables';
import { openDocMaker } from './docMaker';
import { hubDoc, newMoveOf, readHubTrail } from './rottaHubTrail';

// The client's identity document, recognised by the server as it arrives
// (RottaHub::ClientPaper), and the ways into "Fazer contrato".
export const PAPER_KEY = 'rotta_client_paper';
const PAPER_NAME = { cnh: 'a CNH', rg: 'o RG', cpf: 'o CPF', cnpj: 'o CNPJ' };
const MADE = ['sending', 'sent', 'viewed', 'partial', 'signed'];

// Whether this client still has a contract to be made.
export const contractPending = contact => {
  if (newMoveOf(contact)?.waiting) return true;
  return !(readHubTrail(contact)?.freights || []).some(
    freight =>
      freight.status !== 'canceled' &&
      MADE.includes(hubDoc(freight, 'contract').state)
  );
};

// { messageIds, name } of the document in the conversation, or null.
export const clientPaper = (conversation, contact) => {
  const paper = conversation?.additional_attributes?.[PAPER_KEY];
  if (!paper?.message_ids?.length || !contractPending(contact)) return null;
  return {
    messageIds: paper.message_ids,
    name: PAPER_NAME[paper.kind] || 'o documento',
  };
};

export const openContract = ({ conversationId, contact, messageId = null }) => {
  const opened = openDocMaker({
    type: 'contract',
    contact,
    conversationId,
    messageId,
  });
  if (!opened)
    useAlert(
      'Há um documento em preenchimento. Conclua ou feche antes de abrir outro.'
    );
  return opened;
};

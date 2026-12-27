import { hubDayLabel, hubTimeLabel } from 'dashboard/helper/rottaHubTrail';

const DOC_KEYS = {
  contract: 'CONTRACT',
  service_order: 'SERVICE_ORDER',
  inventory: 'INVENTORY',
};

const STATES = [
  'missing',
  'sending',
  'sent',
  'viewed',
  'partial',
  'signed',
  'refused',
  'expired',
  'canceled',
  'failed',
  'archived',
];

export const docName = (t, key, long = false) =>
  t(`ROTTA_HUB.${long ? 'DOCS_LONG' : 'DOCS'}.${DOC_KEYS[key]}`);

export const docStateText = (t, doc) => {
  if (doc?.state === 'partial') {
    const signed = (doc.signers || []).find(
      signer => signer.status === 'signed'
    );
    if (signed) {
      return t(
        signed.role === 'driver'
          ? 'ROTTA_HUB.PARTIAL_DRIVER'
          : 'ROTTA_HUB.PARTIAL_CUSTOMER'
      );
    }
  }
  const state = STATES.includes(doc?.state) ? doc.state : 'missing';
  return t(`ROTTA_HUB.STATES.${state.toUpperCase()}`);
};

export const docSummary = (t, key, doc) =>
  t('ROTTA_HUB.SUMMARY', {
    doc: docName(t, key, true),
    state: docStateText(t, doc),
  });

export const roleName = (t, role) =>
  t(`ROTTA_HUB.ROLES.${role === 'driver' ? 'DRIVER' : 'CUSTOMER'}`);

// Nobody is being waited for once the send is canceled or out of time.
const isOver = doc => ['canceled', 'expired'].includes(doc?.state);

export const signerTone = (status, doc) => {
  if (status === 'signed') return 'signed';
  if (status === 'refused') return 'alert';
  if (status === 'missing' || isOver(doc)) return 'idle';
  return 'waiting';
};

export const signerText = (t, signer, doc) => {
  if (signer.status === 'signed') {
    return signer.signed_at
      ? t('ROTTA_HUB.SIGNER.SIGNED', {
          day: hubDayLabel(signer.signed_at),
          time: hubTimeLabel(signer.signed_at),
        })
      : t('ROTTA_HUB.SIGNER.SIGNED_NO_DATE');
  }
  if (signer.status === 'viewed' && !isOver(doc))
    return t('ROTTA_HUB.SIGNER.VIEWED');
  if (signer.status === 'refused') return t('ROTTA_HUB.SIGNER.REFUSED');
  if (signer.status === 'missing') return t('ROTTA_HUB.SIGNER.MISSING');
  if (isOver(doc)) return t('ROTTA_HUB.SIGNER.NOT_SIGNED');
  return t('ROTTA_HUB.SIGNER.WAITING');
};

const freightDate = (t, freight) =>
  freight?.collection_date
    ? t('ROTTA_HUB.FREIGHTS.COLLECTION', {
        day: hubDayLabel(freight.collection_date),
      })
    : t('ROTTA_HUB.FREIGHTS.NO_DATE');

// "2º transporte, coleta 10/03" from the second move on.
export const freightCollection = (t, freight) =>
  freight?.number > 1
    ? `${t('ROTTA_HUB.FREIGHTS.NUMBER', { number: freight.number })}, ${freightDate(t, freight).toLowerCase()}`
    : freightDate(t, freight);

const FREIGHT_STATUS = {
  finished: 'ROTTA_HUB.FREIGHTS.FINISHED',
  canceled: 'ROTTA_HUB.FREIGHTS.CANCELED',
};
export const freightDetail = (t, freight) =>
  `${t('ROTTA_HUB.FREIGHTS.CODE', {
    code: String(freight?.code || '').toUpperCase(),
  })}, ${t(FREIGHT_STATUS[freight?.status] || 'ROTTA_HUB.FREIGHTS.ACTIVE')}`;

// The team dials and pastes Brazilian numbers as DDD + number, digits only:
// "+5583999727929" is "83999727929". A number from another country keeps its
// digits, country code included.
export const localPhone = phone => {
  const digits = String(phone || '').replace(/\D/g, '');
  if (digits.startsWith('55') && [12, 13].includes(digits.length)) {
    return digits.slice(2);
  }
  return digits;
};

// "(83) 99972-7929" for a Brazilian number; other numbers as they came.
export const formatLocalPhone = phone => {
  const digits = localPhone(phone);
  if (digits.length === 11)
    return `(${digits.slice(0, 2)}) ${digits.slice(2, 7)}-${digits.slice(7)}`;
  if (digits.length === 10)
    return `(${digits.slice(0, 2)}) ${digits.slice(2, 6)}-${digits.slice(6)}`;
  return String(phone || '');
};

// "558399…@s.whatsapp.net" says the same as the phone number: not worth a row.
export const isWhatsappJid = value =>
  /@(s\.whatsapp\.net|c\.us)$/i.test(String(value || ''));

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

// "558399…@s.whatsapp.net" says the same as the phone number: not worth a row.
export const isWhatsappJid = value =>
  /@(s\.whatsapp\.net|c\.us)$/i.test(String(value || ''));

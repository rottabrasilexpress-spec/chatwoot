import { formatMoney, groupName } from 'dashboard/helper/driverGroup';
import { freightProfile, isPreviousMove } from 'dashboard/helper/rottaHubTrail';
import { profileUpdate } from 'dashboard/helper/rottaProfileDraft';

// What the driver gets lives in the move profile. Every screen that changes it
// comes through here; the server takes it to the hub (RottaHub::DriverValue).
export const driverValueOf = (contact, freightId = '') =>
  formatMoney(freightProfile(contact, freightId).driver_value) || '';

// A finished move keeps the value it had.
export const canChangeDriverValue = (contact, freightId = '') =>
  Boolean(contact?.id) && !isPreviousMove(contact, freightId);

// Resolves to true when something was really saved.
export const saveDriverValue = async (store, contact, freightId, amount) => {
  const next = formatMoney(amount);
  if (!next || !canChangeDriverValue(contact, freightId)) return false;
  if (driverValueOf(contact, freightId) === next) return false;
  const saved =
    contact.custom_attributes?.rotta_move_profile ||
    contact.custom_attributes?.rottaMoveProfile ||
    {};
  await store.dispatch('contacts/update', {
    id: contact.id,
    customAttributes: profileUpdate(saved, { driver_value: next }),
  });
  return true;
};

export const driverGroupName = (contact, freightId, value) => {
  const { origin, destination } = freightProfile(contact, freightId);
  return groupName({ origin, destination, value });
};

import {
  getLabelPresentationColor,
  getLabelPresentationTitle,
} from 'dashboard/helper/rottaLabelPresentation';
import { showLabelSwap } from 'dashboard/helper/rottaLabelToast';

/**
 * Shows the labels a contract changed (RottaHub::ClosedLabel): the answer of
 * "Fazer contrato" or the rotta_hub.labels_updated event. Also the ones of a
 * move somebody finished (Rotta::Calendar::Finish).
 * @param {Object} change - { contact_name, reason, added, removed, kept }
 * @param {Array} catalog - labels of the account, for their colours
 */
export const notifyClosedLabels = (change, catalog = []) => {
  const present = titles =>
    (titles || []).map(title => {
      const label = catalog.find(item => item.title === title) || { title };
      return {
        title: getLabelPresentationTitle(label),
        color: getLabelPresentationColor(label),
      };
    });

  return showLabelSwap({
    contactName: change?.contact_name || '',
    reason: change?.reason,
    added: present(change?.added),
    removed: present(change?.removed),
    kept: present(change?.kept),
  });
};

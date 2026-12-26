import { frontendURL } from '../../../helper/URLHelper';
import { ROLES } from 'dashboard/constants/permissions.js';

const SettingsWrapper = () => import('../settings/SettingsWrapper.vue');

const QuotePdf = () => import('./QuotePdf.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/pdf'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'rotta_quote_pdf',
          meta: { permissions: ROLES },
          component: QuotePdf,
        },
      ],
    },
  ],
};

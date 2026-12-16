import { frontendURL } from '../../../helper/URLHelper';
import { ROLES } from 'dashboard/constants/permissions.js';

const GmailPage = () => import('./GmailPage.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/gmail'),
      name: 'rotta_gmail',
      meta: { permissions: ROLES },
      component: GmailPage,
    },
  ],
};

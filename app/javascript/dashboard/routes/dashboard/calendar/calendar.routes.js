import { frontendURL } from '../../../helper/URLHelper';
import { ROLES } from 'dashboard/constants/permissions.js';

const CalendarPage = () => import('./CalendarPage.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/calendario'),
      name: 'rotta_calendar',
      meta: { permissions: ROLES },
      component: CalendarPage,
    },
  ],
};

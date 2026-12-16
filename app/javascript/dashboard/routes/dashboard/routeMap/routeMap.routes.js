import { frontendURL } from '../../../helper/URLHelper';
import { ROLES } from 'dashboard/constants/permissions.js';

const RouteMapPage = () => import('./RouteMapPage.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/mapa'),
      name: 'rotta_route_map',
      meta: { permissions: ROLES },
      component: RouteMapPage,
    },
  ],
};

import { frontendURL } from '../../../../helper/URLHelper';
import { ROLES } from 'dashboard/constants/permissions.js';

const SettingsWrapper = () => import('../SettingsWrapper.vue');

const CalculatorIndex = () => import('./Index.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/calculator'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'calculator_index',
          meta: {
            permissions: ROLES,
          },
          component: CalculatorIndex,
        },
      ],
    },
  ],
};

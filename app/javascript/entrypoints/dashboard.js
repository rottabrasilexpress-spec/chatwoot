import { createApp } from 'vue';
import { createI18n } from 'vue-i18n';

import axios from 'axios';
// Global Components
import WootWizard from 'components/ui/Wizard.vue';
import FloatingVue from 'floating-vue';
import WootUiKit, { uiKitLoaders } from 'dashboard/components';
import App from 'dashboard/App.vue';
import { prepareDashboardI18n } from 'dashboard/i18n/localeLoader';
import createAxios from 'dashboard/helper/APIHelper';

import commonHelpers from 'dashboard/helper/commons';
import { lazyScreens, preloadWhenIdle } from 'dashboard/helper/idlePreload';
import { reloadStaleTab } from 'dashboard/helper/staleTabReload';
import { sync } from 'vuex-router-sync';
import { createPinia } from 'pinia';
import router, { initalizeRouter } from 'dashboard/routes';
import { loadConversationView } from 'dashboard/routes/dashboard/conversation/conversation.routes';
import store from 'dashboard/store';
import constants from 'dashboard/constants/globals';
import * as Sentry from '@sentry/vue';
import {
  initializeAnalyticsEvents,
  initializeChatwootEvents,
} from 'dashboard/helper/scriptHelpers.js';
import FluentIcon from 'shared/components/FluentIcon/DashboardIcon.vue';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import { domPurifyConfig } from 'shared/helpers/HTMLSanitizer.js';

import { vResizeObserver } from '@vueuse/components';
import { directive as onClickaway } from 'vue3-click-away';
import { installMobileTapGuard } from 'shared/helpers/mobileTapGuard';

import 'floating-vue/dist/style.css';
import '@chatwoot/viz/style.css';

// The first screen, in parallel with the person's profile. The router asks for
// the same file later and reports a failure then.
loadConversationView().catch(() => {});

const i18n = createI18n({
  legacy: false, // https://github.com/intlify/vue-i18n/issues/1902
  locale: 'en',
  fallbackLocale: 'en',
  messages: {},
});

sync(store, router);

const pinia = createPinia();

const app = createApp(App);
app.use(i18n);
app.use(store);
app.use(pinia);
app.use(router);

// [VITE] Disabled this, need to renable later
if (window.errorLoggingConfig) {
  Sentry.init({
    app,
    dsn: window.errorLoggingConfig,
    denyUrls: [
      // Chrome extensions
      /^chrome:\/\//i,
      /chrome-extension:/i,
      /extensions\//i,

      // Locally saved copies
      /file:\/\//i,

      // Safari extensions.
      /safari-web-extension:/i,
      /safari-extension:/i,
    ],
    integrations: [Sentry.browserTracingIntegration({ router })],
    ignoreErrors: [
      'ResizeObserver loop completed with undelivered notifications',
    ],
  });
}

app.use(VueDOMPurifyHTML, domPurifyConfig);
app.use(WootUiKit);
app.use(FloatingVue, {
  instantMove: true,
  arrowOverflow: false,
  disposeTimeout: 5000000,
  // Use the `fixed` strategy so tooltips are positioned relative to the viewport.
  // With the default `absolute` strategy, a hidden tooltip lingers at a stale offset
  // and adds to the page's scroll height, letting the whole dashboard over-scroll.
  // Fixed elements never affect scroll height, so this can't happen.
  themes: {
    tooltip: {
      strategy: 'fixed',
    },
  },
});

app.component('woot-wizard', WootWizard);
app.component('fluent-icon', FluentIcon);

app.directive('resize', vResizeObserver);
app.directive('on-clickaway', onClickaway);

// Phones: a tap outside an open menu only closes it.
installMobileTapGuard();

// load common helpers into js
commonHelpers();
window.WootConstants = constants;
window.axios = createAxios(axios);
// [VITE] Disabled this we don't need it, we can use `useEmitter` directly
// app.prototype.$emitter = emitter;

initializeChatwootEvents();
initializeAnalyticsEvents();
initalizeRouter();
reloadStaleTab(router);

// This file is a module, so the page is already parsed here: there is no need to
// wait for every image and icon (window.onload) before showing the chat.
prepareDashboardI18n(i18n, window.chatwootConfig?.selectedLocale || 'en').then(
  () => {
    app.mount('#app');
    // Most used first. The client's profile comes with the conversation screen.
    preloadWhenIdle([
      () => import('dashboard/routes/dashboard/calendar/CalendarPage.vue'),
      () =>
        import(
          'dashboard/components-next/NewConversation/components/ComposeNewConversationForm.vue'
        ),
      ...uiKitLoaders,
      ...lazyScreens(router),
    ]);
  }
);

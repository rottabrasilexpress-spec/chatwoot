<script>
import { mapGetters } from 'vuex';
import LoadingState from './components/widgets/LoadingState.vue';
import NetworkNotification from './components/NetworkNotification.vue';
import StatusBanner from './components/app/StatusBanner.vue';
import PaymentPendingBanner from './components/app/PaymentPendingBanner.vue';
import PendingEmailVerificationBanner from './components/app/PendingEmailVerificationBanner.vue';
import LowBackupCodesBanner from './components/app/LowBackupCodesBanner.vue';
import RottaFollowUpAlertsBanner from './components/app/RottaFollowUpAlertsBanner.vue';
import vueActionCable from './helper/actionCable';
import { useRouter } from 'vue-router';
import { useStore } from 'dashboard/composables/store';
import WootSnackbarBox from './components/SnackbarContainer.vue';
import { setColorTheme } from './helper/themeHelper';
import { isOnOnboardingView } from 'v3/helpers/RouteHelper';
import { useAccount } from 'dashboard/composables/useAccount';
import { useFontSize } from 'dashboard/composables/useFontSize';
import { verifyServiceWorkerExistence } from './helper/pushHelper';
import ReconnectService from 'dashboard/helper/ReconnectService';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';
import './assets/css/rotta-themes.css';
import './assets/css/rotta-theme-switch.css';
import './assets/css/rotta-phone.css';
import CaioAttentionAlertHost from './components-next/CaioAttentionAlert/CaioAttentionAlertHost.vue';
import RottaLabelToastHost from './components-next/RottaLabelToast/RottaLabelToastHost.vue';
import RottaMailToastHost from './components-next/RottaMailToast/RottaMailToastHost.vue';
import { ensureDashboardLocale } from './i18n/localeLoader';
import { defineAsyncComponent } from 'vue';
import { routeMapWindow } from 'dashboard/helper/rottaRouteMap';
import { docMaker } from 'dashboard/helper/docMaker';
import { moveDialog } from 'dashboard/helper/moveDialog';
import { cancelDialog } from 'dashboard/helper/moveCancel';
import { hubDocWindow } from 'dashboard/helper/hubDocWindow';
import { paymentWindow } from 'dashboard/helper/rottaPayments';
import { futureMoveSheet } from 'dashboard/composables/useFutureMove';
import { reportWindow } from 'dashboard/helper/rottaReport';
import { teamWindow } from 'dashboard/helper/rottaTeam';
import { nextAnnouncement } from 'dashboard/helper/rottaAnnouncements';
import { endReplay, newsWindow } from 'dashboard/helper/rottaNews';
import { startErrorTrail } from 'dashboard/helper/errorTrail';
import {
  keepNotices,
  phoneApp,
  startPhoneApp,
} from 'dashboard/helper/phoneApp';
import { isPending, training } from 'dashboard/helper/rottaTraining';
import { hasNews } from './components-next/RottaNews/newsConfig';

export default {
  name: 'App',

  components: {
    LoadingState,
    NetworkNotification,
    UpdateBanner: defineAsyncComponent(
      () => import('./components/app/UpdateBanner.vue')
    ),
    StatusBanner,
    PaymentPendingBanner,
    WootSnackbarBox,
    PendingEmailVerificationBanner,
    LowBackupCodesBanner,
    RottaFollowUpAlertsBanner,
    CaioAttentionAlertHost,
    RottaLabelToastHost,
    RottaMailToastHost,
    RottaNewsTour: defineAsyncComponent(
      () => import('./components-next/RottaNews/RottaNewsTour.vue')
    ),
    TrainingWindow: defineAsyncComponent(
      () => import('./components-next/RottaTraining/TrainingWindow.vue')
    ),
    NewsWindow: defineAsyncComponent(
      () => import('./components-next/RottaNews/NewsWindow.vue')
    ),
    RouteMapWindow: defineAsyncComponent(
      () => import('./components-next/RottaMap/RouteMapWindow.vue')
    ),
    DocMaker: defineAsyncComponent(
      () => import('./components-next/RottaDocs/DocMaker.vue')
    ),
    MoveDialog: defineAsyncComponent(
      () => import('./components-next/RottaMoves/MoveDialog.vue')
    ),
    CancelDialog: defineAsyncComponent(
      () => import('./components-next/RottaMoves/CancelDialog.vue')
    ),
    HubDocWindow: defineAsyncComponent(
      () => import('./components-next/RottaHub/HubDocWindow.vue')
    ),
    ReportWindow: defineAsyncComponent(
      () => import('./components-next/RottaReport/ReportWindow.vue')
    ),
    TeamWindow: defineAsyncComponent(
      () => import('./components-next/RottaTeam/TeamWindow.vue')
    ),
    ReportNotice: defineAsyncComponent(
      () => import('./components-next/RottaTeam/ReportNotice.vue')
    ),
    AnnouncementNotice: defineAsyncComponent(
      () => import('./components-next/RottaTeam/AnnouncementNotice.vue')
    ),
    PhoneAppWindow: defineAsyncComponent(
      () => import('./components-next/RottaApp/PhoneAppWindow.vue')
    ),
    PaymentWindow: defineAsyncComponent(
      () => import('./components-next/RottaPayments/PaymentWindow.vue')
    ),
    FutureMoveSheet: defineAsyncComponent(
      () => import('./components-next/RottaFuture/FutureMoveSheet.vue')
    ),
  },
  setup() {
    const router = useRouter();
    const store = useStore();
    const { accountId } = useAccount();
    // Use the font size composable (it automatically sets up the watcher)
    const { currentFontSize } = useFontSize();
    const { uiSettings } = useUISettings();
    const { restoreTheme, loadSavedTheme, followOtherTabs } = useRottaTheme();
    restoreTheme();
    followOtherTabs();
    startErrorTrail();

    return {
      routeMapWindow,
      docMaker,
      moveDialog,
      cancelDialog,
      hubDocWindow,
      paymentWindow,
      futureMoveSheet,
      reportWindow,
      teamWindow,
      nextAnnouncement,
      phoneApp,
      newsWindow,
      endReplay,
      training,
      router,
      store,
      currentAccountId: accountId,
      currentFontSize,
      uiSettings,
      loadSavedTheme,
    };
  },
  data() {
    return {
      latestChatwootVersion: null,
      reconnectService: null,
    };
  },
  computed: {
    ...mapGetters({
      getAccount: 'accounts/getAccount',
      isRTL: 'accounts/isRTL',
      currentUser: 'getCurrentUser',
      authUIFlags: 'getAuthUIFlags',
    }),
    // Once the person is known: before that the settings are empty.
    showRottaNews() {
      if (!this.currentUser?.id) return false;
      if (this.newsWindow.replay) return true;
      // Who is new learns everything in "Integração" first, not update by update.
      if (!this.teamWindow.known || this.training.open || isPending())
        return false;
      return hasNews(this.uiSettings);
    },
    hideOnOnboardingView() {
      return !isOnOnboardingView(this.$route);
    },
  },

  watch: {
    // Only when the person signs in: later answers from the server can be
    // older than the colour just picked.
    'currentUser.id': {
      immediate: true,
      handler(id) {
        if (id)
          this.loadSavedTheme(
            this.uiSettings?.rotta_theme,
            this.uiSettings?.rotta_custom_colors
          );
      },
    },
    currentAccountId: {
      immediate: true,
      handler() {
        if (this.currentAccountId) {
          this.initializeAccount();
        }
      },
    },
  },
  mounted() {
    this.initializeColorTheme();
    this.listenToThemeChanges();
    startPhoneApp(this.router);
    // If user locale is set, use it; otherwise use account locale
    this.setLocale(
      this.uiSettings?.locale || window.chatwootConfig.selectedLocale
    );
  },
  unmounted() {
    if (this.reconnectService) {
      this.reconnectService.disconnect();
    }
  },
  methods: {
    initializeColorTheme() {
      setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
    },
    listenToThemeChanges() {
      const mql = window.matchMedia('(prefers-color-scheme: dark)');
      mql.onchange = e => setColorTheme(e.matches);
    },
    async setLocale(locale) {
      if (locale) {
        await ensureDashboardLocale(this.$root.$i18n, locale);
      }
    },
    async initializeAccount() {
      await this.$store.dispatch('accounts/get');
      this.$store.dispatch('setActiveAccount', {
        accountId: this.currentAccountId,
      });
      const account = this.getAccount(this.currentAccountId);
      const { locale, latest_chatwoot_version: latestChatwootVersion } =
        account;
      const { pubsub_token: pubsubToken } = this.currentUser || {};
      // If user locale is set, use it; otherwise use account locale
      this.setLocale(this.uiSettings?.locale || locale);
      this.latestChatwootVersion = latestChatwootVersion;
      vueActionCable.init(this.store, pubsubToken, this.router);
      this.reconnectService = new ReconnectService(this.store, this.router);
      window.reconnectService = this.reconnectService;

      verifyServiceWorkerExistence(() =>
        keepNotices(this.currentUser?.id).catch(() => {})
      );
    },
  },
};
</script>

<template>
  <div
    v-if="!authUIFlags.isFetching"
    id="app"
    class="rotta-app-root flex flex-col w-full h-screen min-h-0 bg-n-background"
    :dir="isRTL ? 'rtl' : 'ltr'"
  >
    <UpdateBanner
      v-if="latestChatwootVersion"
      :latest-chatwoot-version="latestChatwootVersion"
    />
    <StatusBanner />
    <template v-if="currentAccountId">
      <PendingEmailVerificationBanner v-if="hideOnOnboardingView" />
      <PaymentPendingBanner v-if="hideOnOnboardingView" />
      <LowBackupCodesBanner v-if="hideOnOnboardingView" />
      <RottaFollowUpAlertsBanner v-if="hideOnOnboardingView" />
    </template>
    <router-view v-slot="{ Component }">
      <transition name="fade" mode="out-in">
        <component :is="Component" />
      </transition>
    </router-view>
    <WootSnackbarBox />
    <NetworkNotification />
    <CaioAttentionAlertHost v-if="currentAccountId" />
    <RottaLabelToastHost v-if="currentAccountId" />
    <RottaMailToastHost v-if="currentAccountId" />
    <RouteMapWindow v-if="currentAccountId && routeMapWindow.open" />
    <PaymentWindow v-if="currentAccountId && paymentWindow.open" />
    <FutureMoveSheet
      v-if="currentAccountId && futureMoveSheet.open"
      :key="futureMoveSheet.conversationId"
    />
    <HubDocWindow v-if="currentAccountId && hubDocWindow.mounted" />
    <DocMaker v-if="currentAccountId && docMaker.open" />
    <MoveDialog v-if="currentAccountId && moveDialog.open" />
    <CancelDialog v-if="currentAccountId && cancelDialog.open" />
    <ReportWindow v-if="currentAccountId && reportWindow.open" />
    <TeamWindow v-if="currentAccountId && teamWindow.open" />
    <ReportNotice v-if="currentAccountId && teamWindow.notice" />
    <AnnouncementNotice
      v-if="
        currentAccountId && nextAnnouncement && !showRottaNews && !training.open
      "
    />
    <PhoneAppWindow v-if="currentAccountId && phoneApp.open" />
    <NewsWindow v-if="currentAccountId && newsWindow.open" />
    <TrainingWindow
      v-if="currentAccountId && hideOnOnboardingView && training.open"
      :key="training.mode"
    />
    <RottaNewsTour
      v-if="currentAccountId && hideOnOnboardingView && showRottaNews"
      :key="newsWindow.replay || 'pending'"
      :replay="newsWindow.replay || ''"
      @done="newsWindow.replay && endReplay()"
    />
  </div>
  <!-- Same look as the placeholder in views/layouts/vueapp.html.erb -->
  <div v-else class="rotta-app-root w-full h-screen bg-n-background">
    <LoadingState />
  </div>
</template>

<style lang="scss">
@import './assets/scss/app';

/* What the screen really shows, without the browser bars, and clear of the
   notch and of the line at the bottom of the phones without a button. */
.rotta-app-root {
  height: 100dvh;
  padding: 0 env(safe-area-inset-right) env(safe-area-inset-bottom)
    env(safe-area-inset-left);
}

@media (max-width: 767px) {
  .rotta-app-root aside {
    padding-bottom: env(safe-area-inset-bottom);
  }

  #mobile-sidebar-launcher {
    bottom: calc(1rem + env(safe-area-inset-bottom));
  }
}

.v-popper--theme-tooltip .v-popper__inner {
  background: black !important;
  font-size: 0.75rem;
  padding: 4px 8px !important;
  border-radius: 6px;
  font-weight: 400;
}

.v-popper--theme-tooltip .v-popper__arrow-container {
  display: none;
}
</style>

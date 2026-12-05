<script setup>
import { computed, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import {
  alertsSignature,
  useRottaFollowUpAlerts,
} from 'dashboard/composables/useRottaFollowUpAlerts';

const DISMISS_KEY = 'rotta_follow_up_alerts_dismissed';

const SEVERITY_CLASSES = {
  warning: {
    container: 'bg-n-amber-3 border-n-amber-4 text-n-amber-11',
    action: 'bg-n-amber-4 hover:bg-n-amber-5',
    dismiss: 'hover:bg-n-amber-4',
  },
  critical: {
    container: 'bg-n-ruby-3 border-n-ruby-4 text-n-ruby-11',
    action: 'bg-n-ruby-4 hover:bg-n-ruby-5',
    dismiss: 'hover:bg-n-ruby-4',
  },
};

const router = useRouter();
const { isAdmin } = useAdmin();
const currentAccountId = useMapGetter('getCurrentAccountId');
const { alerts } = useRottaFollowUpAlerts({ enabled: isAdmin });

const readDismissed = () => {
  try {
    return window.sessionStorage.getItem(DISMISS_KEY) || '';
  } catch {
    return '';
  }
};
const dismissedSignature = ref(readDismissed());

const signature = computed(() => alertsSignature(alerts.value));

// Dismissing hides only the current set of alerts: a new or changed alert
// (another failure, the connection dropping) shows the banner again.
const shouldShowBanner = computed(
  () =>
    isAdmin.value &&
    alerts.value.length > 0 &&
    signature.value !== dismissedSignature.value
);

const severity = computed(() =>
  alerts.value.some(alert => alert.severity === 'critical')
    ? 'critical'
    : 'warning'
);
const severityClasses = computed(() => SEVERITY_CLASSES[severity.value]);

const primaryMessage = computed(() => alerts.value[0]?.message || '');
const extraCount = computed(() => Math.max(0, alerts.value.length - 1));
const fullMessage = computed(() =>
  alerts.value.map(alert => alert.message).join(' ')
);

const goToFollowUp = () => {
  router.push({
    name: 'rotta_follow_up',
    params: { accountId: currentAccountId.value },
  });
};

const dismissBanner = () => {
  dismissedSignature.value = signature.value;
  try {
    window.sessionStorage.setItem(DISMISS_KEY, signature.value);
  } catch {
    // Private mode: the dismissal simply lasts until reload.
  }
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template -->
<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <div
    v-if="shouldShowBanner"
    role="alert"
    class="flex items-center justify-between gap-3 px-4 py-2 text-sm border-b"
    :class="severityClasses.container"
    :title="fullMessage"
    data-test-id="rotta-follow-up-alerts-banner"
  >
    <div class="flex items-center min-w-0 gap-2">
      <span class="shrink-0 i-lucide-triangle-alert size-4" />
      <span class="truncate">{{ primaryMessage }}</span>
      <span v-if="extraCount" class="shrink-0 font-medium whitespace-nowrap">
        {{
          extraCount === 1 ? '+1 outro aviso' : `+${extraCount} outros avisos`
        }}
      </span>
    </div>
    <div class="flex items-center gap-1 shrink-0">
      <button
        type="button"
        class="px-3 py-1 rounded-lg whitespace-nowrap"
        :class="severityClasses.action"
        @click="goToFollowUp"
      >
        Ver follow-ups
      </button>
      <button
        type="button"
        class="grid rounded-lg size-7 place-content-center"
        :class="severityClasses.dismiss"
        aria-label="Dispensar aviso"
        @click="dismissBanner"
      >
        <span class="i-lucide-x size-4" />
      </button>
    </div>
  </div>
</template>

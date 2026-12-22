<script setup>
import { useI18n } from 'vue-i18n';

// Header of the messages the calculator sent (see rottaFinanceSignature.js):
// what the client sees as a quote block on top of the WhatsApp text.
const { t } = useI18n();
</script>

<template>
  <div class="rotta-finance-signature" data-finance-signature>
    <span class="rotta-finance-signature__icon" aria-hidden="true">
      <span class="i-ph-briefcase-fill size-4" />
    </span>
    <span class="flex min-w-0 flex-col">
      <span class="rotta-finance-signature__name truncate">
        {{ t('ROTTA_MESSAGE.FINANCE_SIGNATURE.NAME') }}
      </span>
      <span class="rotta-finance-signature__company truncate">
        {{ t('ROTTA_MESSAGE.FINANCE_SIGNATURE.COMPANY') }}
      </span>
    </span>
  </div>
</template>

<style scoped>
.rotta-finance-signature {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.375rem 0.625rem 0.375rem 0.375rem;
  margin: 0.125rem -0.25rem 0.125rem;
  background: rgb(var(--slate-12) / 0.06);
  border-radius: 0.625rem;
}

.rotta-finance-signature__icon {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: center;
  width: 1.75rem;
  height: 1.75rem;
  color: #fff;
  background: linear-gradient(180deg, #3b4f74, #2a3a59);
  border-radius: 0.4375rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.18);
}

.rotta-finance-signature__name {
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.2;
  color: rgb(var(--slate-12));
}

.rotta-finance-signature__company {
  font-size: 0.75rem;
  line-height: 1.25;
  color: rgb(var(--slate-11));
}
</style>

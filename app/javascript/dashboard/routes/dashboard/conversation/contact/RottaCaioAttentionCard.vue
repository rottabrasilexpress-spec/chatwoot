<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { hasCaioLabel } from 'dashboard/helper/rottaArchiveRecovery';

// Why the conversation is in Caio Atenção, as the backend recorded it in
// additional_attributes.rotta_caio_attention when it applied the label.
const props = defineProps({
  labels: { type: Array, default: () => [] },
  attributes: { type: Object, default: () => ({}) },
});

const SOURCE_TITLES = {
  regra: 'Regra automática',
  ia: 'Análise da IA',
  contexto: 'Contexto da conversa',
  tempo: 'Sem resposta',
};

const info = computed(() => props.attributes?.rotta_caio_attention || null);
const hasLabel = computed(() => hasCaioLabel(props.labels));
const visible = computed(() => hasLabel.value && info.value?.reason);
// A WhatsApp reply arrives as "> citação --- **Reply:** resposta": show the answer.
const excerpt = computed(() => {
  const text = String(info.value?.excerpt || '');
  const reply = text.split(/\*\*Reply:\*\*/).pop();
  return reply
    .replace(/^[\s>-]+/, '')
    .replace(/[*_~]/g, '')
    .trim();
});

const formatDate = value => {
  const date = new Date(value);
  if (!value || Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    dateStyle: 'short',
    timeStyle: 'short',
  }).format(date);
};

const sourceLabel = computed(() => {
  const title = SOURCE_TITLES[info.value?.source] || 'Automático';
  const confidence = Number(info.value?.confidence);
  if (info.value?.source === 'ia' && confidence > 0)
    return `${title} (${Math.round(confidence * 100)}% de certeza)`;
  return title;
});
</script>

<template>
  <section v-if="visible" class="rotta-caio-card">
    <header>
      <Icon icon="i-lucide-hand-helping" class="size-4 shrink-0" />
      <span>Por que está em Caio Atenção</span>
    </header>

    <div v-if="info.recovered_from_archive" class="rotta-caio-card__recovered">
      <Icon icon="i-lucide-archive-restore" class="size-4 shrink-0" />
      <div>
        <strong>Cliente recuperado dos arquivados automaticamente</strong>
        <small v-if="info.archived_at">
          Estava arquivado desde {{ formatDate(info.archived_at) }}
        </small>
      </div>
    </div>

    <p class="rotta-caio-card__reason">{{ info.reason }}</p>
    <p v-if="info.detail" class="rotta-caio-card__detail">{{ info.detail }}</p>
    <blockquote v-if="excerpt">{{ excerpt }}</blockquote>

    <footer>
      <span>{{ sourceLabel }}</span>
      <span v-if="info.applied_at">{{ formatDate(info.applied_at) }}</span>
    </footer>
  </section>
</template>

<style scoped>
.rotta-caio-card {
  display: grid;
  gap: 0.5rem;
  margin: 0.75rem 0.5rem 0;
  border: 1px solid rgb(var(--border-weak));
  border-radius: 0.75rem;
  padding: 0.875rem;
  background: rgba(var(--alpha-2));
  box-shadow: inset 0 2px 0 #e8a317;
}

.rotta-caio-card header,
.rotta-caio-card footer,
.rotta-caio-card__recovered {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.rotta-caio-card header {
  color: rgb(var(--slate-12));
  font-size: 0.875rem;
  font-weight: 600;
}

.rotta-caio-card__recovered {
  align-items: flex-start;
  border-radius: 0.5rem;
  padding: 0.5rem 0.625rem;
  background: rgb(var(--brand) / 0.1);
  color: rgb(var(--brand));
}

.rotta-caio-card__recovered div {
  display: grid;
  gap: 0.125rem;
}

.rotta-caio-card__recovered strong {
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.3;
}

.rotta-caio-card__recovered small {
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
}

.rotta-caio-card__reason {
  margin: 0;
  color: rgb(var(--slate-12));
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.4;
}

.rotta-caio-card__detail {
  margin: 0;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  line-height: 1.4;
}

.rotta-caio-card blockquote {
  display: -webkit-box;
  margin: 0;
  overflow: hidden;
  border-left: 2px solid rgb(var(--border-strong));
  padding: 0.125rem 0 0.125rem 0.625rem;
  color: rgb(var(--slate-11));
  font-size: 0.8125rem;
  line-height: 1.45;
  white-space: pre-line;
  overflow-wrap: anywhere;
  -webkit-line-clamp: 5;
  -webkit-box-orient: vertical;
}

.rotta-caio-card footer {
  justify-content: space-between;
  color: rgb(var(--slate-10));
  font-size: 0.6875rem;
}
</style>

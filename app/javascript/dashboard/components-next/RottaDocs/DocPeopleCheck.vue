<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import PaperThumb from './PaperThumb.vue';

// Who signs, against their own document: what will be printed beside what the
// paper says, line by line.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
});
const { accepted, form, identity, papers } = props.maker;

const PEOPLE = {
  customer: { title: 'Cliente', name: 'name', document: 'document' },
  driver: {
    title: 'Motorista',
    name: 'driverName',
    document: 'driverDocument',
  },
};
const stateOf = read => {
  if (!read) return 'none';
  return read.same ? 'same' : 'differs';
};
const people = computed(() => {
  const list = { contract: ['customer'], service_order: ['driver'] };
  const roles = list[props.type] || ['customer', 'driver'];
  return roles.map(role => {
    const { title, name, document } = PEOPLE[role];
    const found = (identity.value.rows || []).filter(row => row.who === role);
    const rows = [
      { key: name, label: 'Nome' },
      { key: document, label: 'CPF ou CNPJ' },
    ].map(row => {
      const read = found.find(item => item.key === row.key);
      return {
        ...row,
        printed: form[row.key],
        read: read?.read || '',
        close: Boolean(read?.close),
        state: stateOf(read),
      };
    });
    const paper = papers.value.find(
      item =>
        item.who === role &&
        (role === 'customer' || item.reading?.kind === 'cnh')
    );
    let state = 'none';
    if (identity.value.state === 'reading') state = 'reading';
    else if (rows.some(row => row.state === 'differs')) state = 'differs';
    else if (found.length) state = 'same';
    return { role, title, rows, paper, state };
  });
});
const SUMMARY = {
  reading: 'Conferindo com o documento',
  same: 'Igual ao documento',
  differs: 'Diferente do documento',
  none: 'Sem documento para comparar',
};
const ICON = {
  same: 'i-lucide-check',
  differs: 'i-lucide-triangle-alert',
  none: 'i-lucide-minus',
};
const needsLook = computed(() =>
  ['differs', 'failed'].includes(identity.value.state)
);
const toggle = () =>
  accepted.has('identity')
    ? accepted.delete('identity')
    : accepted.add('identity');
</script>

<template>
  <div class="people" aria-live="polite">
    <section
      v-for="person in people"
      :key="person.role"
      class="person"
      :class="`is-${person.state}`"
    >
      <header>
        <span class="person__photo" aria-hidden="true">
          <PaperThumb v-if="person.paper" :paper="person.paper" :width="120" />
          <span v-else class="i-lucide-id-card size-5" />
          <span v-if="person.state === 'reading'" class="person__light" />
        </span>
        <span>
          <strong>{{ person.title }}</strong>
          <small>{{ SUMMARY[person.state] }}</small>
        </span>
        <span v-if="ICON[person.state]" class="person__seal" aria-hidden="true">
          <span class="size-4" :class="ICON[person.state]" />
        </span>
      </header>
      <dl>
        <div v-for="row in person.rows" :key="row.key">
          <dt>{{ row.label }}</dt>
          <dd>{{ row.printed || 'Vazio' }}</dd>
          <dd v-if="row.state === 'differs'" class="person__read">
            No documento: <strong>{{ row.read }}</strong>
            <span v-if="row.close">
              É quase igual. Confira letra por letra na foto.
            </span>
          </dd>
        </div>
      </dl>
    </section>
    <div v-if="needsLook" class="people__decide">
      <button
        v-if="identity.state === 'differs'"
        type="button"
        class="fin-btn is-main"
        @click="maker.useIdentity()"
      >
        Usar o que está no documento
      </button>
      <label>
        <input
          type="checkbox"
          :checked="accepted.has('identity')"
          @change="toggle"
        />
        {{
          identity.state === 'differs'
            ? 'O cadastro está certo, manter'
            : 'Não deu para comparar. Conferi o nome e o CPF'
        }}
      </label>
    </div>
  </div>
</template>

<style scoped>
.people {
  display: grid;
  gap: 0.625rem;
}

.person {
  padding: 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.person header {
  display: flex;
  gap: 0.625rem;
  align-items: center;
}

.person header > span:nth-child(2) {
  display: grid;
  flex: 1 1 auto;
  min-width: 0;
}

.person header strong {
  font-size: 0.875rem;
  font-weight: 650;
}

.person header small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.person__photo {
  position: relative;
  display: grid;
  flex: 0 0 auto;
  width: 2.75rem;
  height: 2.75rem;
  overflow: hidden;
  color: var(--f-ink-3);
  background: var(--f-field);
  border-radius: 0.625rem;
  place-items: center;
}

.person__light {
  position: absolute;
  inset: 0;
  background: linear-gradient(
    180deg,
    transparent 30%,
    rgb(var(--rotta-accent-rgb, 176 98 58) / 0.45) 50%,
    transparent 70%
  );
  animation: person-light 1.3s cubic-bezier(0.77, 0, 0.175, 1) infinite
    alternate;
}

@keyframes person-light {
  from {
    transform: translateY(-48%);
  }

  to {
    transform: translateY(48%);
  }
}

.person__seal {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  color: var(--f-ink-2);
  background: var(--f-field);
  border-radius: 999px;
  place-items: center;
}

.is-same .person__seal {
  color: #fff;
  background: var(--f-sage-fill);
}

.is-differs .person__seal {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

.person dl {
  display: grid;
  gap: 0.375rem;
  margin: 0.625rem 0 0;
}

.person dl > div {
  display: grid;
  grid-template-columns: 5.25rem minmax(0, 1fr);
  gap: 0 0.5rem;
}

.person dt {
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.person dd {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 550;
  line-height: 1.4;
  overflow-wrap: anywhere;
}

.person dd.person__read {
  grid-column: 2;
  padding: 0.25rem 0.5rem;
  margin-top: 0.25rem;
  font-size: 0.75rem;
  font-weight: 450;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.5rem;
}

.person__read span {
  display: block;
}

.people__decide {
  display: grid;
  gap: 0.625rem;
  padding: 0.75rem;
  background: var(--f-amber-soft);
  border-radius: 1rem;
}

.people__decide label {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.people__decide input {
  flex: 0 0 auto;
  width: 1.125rem !important;
  height: 1.125rem !important;
  margin: 0 !important;
  accent-color: #35865f;
}

@media (prefers-reduced-motion: reduce) {
  .person__light {
    animation: none;
  }
}
</style>

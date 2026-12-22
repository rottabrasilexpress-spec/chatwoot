<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onMounted, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import RottaAiAPI from 'dashboard/api/rottaAi';

// What the team taught the AI: the length of the answers, rules and models of
// text. Everything here can be changed or erased.
const LENGTHS = [
  { key: 'curto', label: 'Curtas' },
  { key: 'normal', label: 'Na medida' },
  { key: 'detalhado', label: 'Detalhadas' },
];
const ORIGINS = {
  conversa: 'aprendi numa conversa',
  edicao: 'aprendi com o que foi enviado',
  agente: 'escrita à mão',
};

const items = ref([]);
const defaults = ref([]);
const length = ref('normal');
const loading = ref(true);
const failed = ref(false);
const saving = ref(false);
const editing = ref(null);
const titleField = ref(null);

const rules = computed(() => items.value.filter(item => item.kind === 'regra'));
const models = computed(() => {
  const saved = items.value.filter(item => item.kind === 'modelo');
  const taken = saved.map(item => item.title.toLowerCase());
  return [
    ...saved,
    ...defaults.value
      .filter(item => !taken.includes(item.title.toLowerCase()))
      .map(item => ({ ...item, kind: 'modelo', isDefault: true })),
  ];
});

const apply = data => {
  items.value = data.items || [];
  defaults.value = data.defaults || [];
  length.value = data.length || 'normal';
};
const load = async () => {
  loading.value = true;
  failed.value = false;
  try {
    const { data } = await RottaAiAPI.memories();
    apply(data);
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};
onMounted(load);

const run = async (job, done) => {
  if (saving.value) return false;
  saving.value = true;
  try {
    const { data } = await job();
    apply(data);
    if (done) useAlert(done);
    return true;
  } catch (error) {
    useAlert(error?.response?.data?.error || 'Não foi possível salvar agora.');
    return false;
  } finally {
    saving.value = false;
  }
};

const pickLength = async key => {
  if (key === length.value) return;
  const before = length.value;
  length.value = key;
  if (!(await run(() => RottaAiAPI.saveMemory({ length: key }))))
    length.value = before;
};
const edit = async item => {
  editing.value = {
    id: item.isDefault ? null : item.id || null,
    kind: item.kind,
    title: item.title || '',
    body: item.body || '',
  };
  await nextTick();
  titleField.value?.focus();
};
const save = async () => {
  const saved = await run(
    () => RottaAiAPI.saveMemory(editing.value),
    'Guardado. A IA já usa na próxima pergunta.'
  );
  if (saved) editing.value = null;
};
const forget = item =>
  run(() => RottaAiAPI.forgetMemory(item.id), 'Apagado. A IA não usa mais.');
</script>

<template>
  <div class="ai-memory">
    <p v-if="loading" class="ai-memory__hint" role="status">Carregando…</p>
    <div v-else-if="failed" class="ai-memory__hint" role="alert">
      Não consegui abrir a memória agora.
      <button type="button" class="fin-btn is-soft" @click="load">
        Tentar de novo
      </button>
    </div>
    <form
      v-else-if="editing"
      class="fin-card ai-memory__form"
      @submit.prevent="save"
    >
      <label>
        <span>{{
          editing.kind === 'modelo' ? 'Nome do modelo' : 'Assunto'
        }}</span>
        <input
          ref="titleField"
          v-model="editing.title"
          type="text"
          class="fin-input"
          maxlength="60"
          required
        />
      </label>
      <label>
        <span>{{
          editing.kind === 'modelo'
            ? 'Texto do modelo'
            : 'O que a IA deve fazer'
        }}</span>
        <textarea
          v-model="editing.body"
          class="fin-input"
          :rows="editing.kind === 'modelo' ? 14 : 4"
          required
        />
      </label>
      <p v-if="editing.kind === 'modelo'" class="ai-memory__hint">
        Escreva entre colchetes, em maiúsculas, o que muda de um cliente para o
        outro: [NOME], [VALOR].
      </p>
      <footer>
        <button type="button" class="fin-btn is-plain" @click="editing = null">
          Cancelar
        </button>
        <button type="submit" class="fin-btn is-main" :disabled="saving">
          Guardar
        </button>
      </footer>
    </form>
    <template v-else>
      <section>
        <h3>Tamanho das respostas</h3>
        <div
          class="fin-segments"
          role="group"
          aria-label="Tamanho das respostas"
        >
          <button
            v-for="option in LENGTHS"
            :key="option.key"
            type="button"
            :class="{ 'is-on': length === option.key }"
            :aria-pressed="length === option.key"
            @click="pickLength(option.key)"
          >
            {{ option.label }}
          </button>
        </div>
      </section>
      <section>
        <header>
          <h3>Regras</h3>
          <button
            type="button"
            class="fin-btn is-soft"
            @click="edit({ kind: 'regra' })"
          >
            <span class="i-lucide-plus size-3.5" aria-hidden="true" />
            Nova regra
          </button>
        </header>
        <p v-if="!rules.length" class="ai-memory__hint">
          Nenhuma ainda. Diga na conversa “a partir de agora, sempre…” e a IA
          guarda aqui. Ela também aprende quando você muda um texto dela antes
          de enviar.
        </p>
        <ul v-else>
          <li
            v-for="item in rules"
            :key="item.id"
            class="fin-card ai-memory__item"
          >
            <button type="button" class="ai-memory__open" @click="edit(item)">
              <strong>{{ item.title }}</strong>
              <span>{{ item.body }}</span>
              <small>
                {{
                  [item.author, ORIGINS[item.origin]].filter(Boolean).join(', ')
                }}
              </small>
            </button>
            <button
              type="button"
              class="ai-memory__erase"
              :aria-label="`Apagar a regra ${item.title}`"
              title="Apagar"
              :disabled="saving"
              @click="forget(item)"
            >
              <span class="i-lucide-trash-2 size-4" aria-hidden="true" />
            </button>
          </li>
        </ul>
      </section>
      <section>
        <header>
          <h3>Modelos de texto</h3>
          <button
            type="button"
            class="fin-btn is-soft"
            @click="edit({ kind: 'modelo' })"
          >
            <span class="i-lucide-plus size-3.5" aria-hidden="true" />
            Novo modelo
          </button>
        </header>
        <ul>
          <li
            v-for="item in models"
            :key="item.id || item.title"
            class="fin-card ai-memory__item"
          >
            <button type="button" class="ai-memory__open" @click="edit(item)">
              <strong>{{ item.title }}</strong>
              <span class="is-model">{{ item.body }}</span>
              <small>{{
                item.isDefault ? 'padrão da Rotta' : item.author
              }}</small>
            </button>
            <button
              v-if="!item.isDefault"
              type="button"
              class="ai-memory__erase"
              :aria-label="`Apagar o modelo ${item.title}`"
              title="Apagar"
              :disabled="saving"
              @click="forget(item)"
            >
              <span class="i-lucide-trash-2 size-4" aria-hidden="true" />
            </button>
          </li>
        </ul>
      </section>
    </template>
  </div>
</template>

<style scoped>
.ai-memory {
  display: grid;
  gap: 1.5rem;
  align-content: start;
  height: 100%;
  padding: 1rem 1rem 1.5rem;
  overflow-y: auto;
  scrollbar-width: thin;
}

.ai-memory section {
  display: grid;
  gap: 0.625rem;
}

.ai-memory header,
.ai-memory footer {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
}

.ai-memory footer {
  justify-content: flex-end;
}

.ai-memory h3 {
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.ai-memory ul {
  display: grid;
  gap: 0.5rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.ai-memory__hint {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.ai-memory__item {
  display: flex;
  gap: 0.25rem;
  align-items: flex-start;
  padding: 0.25rem;
}

.ai-memory__open {
  display: grid;
  flex: 1 1 auto;
  gap: 0.1875rem;
  min-width: 0;
  padding: 0.5rem 0.625rem;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.ai-memory__open strong {
  font-size: 0.8125rem;
  font-weight: 650;
}

.ai-memory__open span {
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
  overflow-wrap: anywhere;
}

.ai-memory__open .is-model {
  display: -webkit-box;
  overflow: hidden;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.ai-memory__open small {
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

.ai-memory__erase {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink-3);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

@media (hover: hover) and (pointer: fine) {
  .ai-memory__open:hover {
    background: var(--f-field);
  }

  .ai-memory__erase:hover {
    color: var(--f-brick);
    background: var(--f-brick-soft);
  }
}

.ai-memory__form,
.ai-memory__form label {
  display: grid;
  gap: 0.5rem;
}

.ai-memory__form {
  gap: 0.875rem;
}

.ai-memory__form label > span {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}
</style>

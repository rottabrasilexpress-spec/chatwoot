<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, reactive, ref, watch } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import GoogleMapsButton from 'dashboard/components-next/RottaMap/GoogleMapsButton.vue';
import { bestAddress } from 'dashboard/helper/rottaRouteMap';

const props = defineProps({
  contact: {
    type: Object,
    default: () => ({}),
  },
  conversationId: {
    type: [Number, String],
    default: undefined,
  },
});

const PROFILE_KEY = 'rotta_move_profile';

// Google Maps shortcut: the fullest address typed (street, else city), so
// the route opens already filled with the client's origin and destination.
const mapOrigin = computed(() =>
  // eslint-disable-next-line no-use-before-define
  bestAddress(form.origin_address, form.origin)
);
const mapDestination = computed(() =>
  // eslint-disable-next-line no-use-before-define
  bestAddress(form.destination_address, form.destination)
);

const store = useStore();
const isSaving = ref(false);
const isFillingWithAi = ref(false);
const isDirty = ref(false);

const createEmptyProfile = () => ({
  origin: '',
  destination: '',
  origin_address: '',
  destination_address: '',
  move_date: '',
  collection_window: '',
  budget_value: '',
  driver_value: '',
  items: '',
  observations: '',
  helpers_origin: 0,
  helpers_destination: 0,
  assembly_items: '',
  disassembly_items: '',
});

const form = reactive(createEmptyProfile());

// 18/12 (Nayane): montagem pedida sem dizer quais móveis, ou pedida depois do orçamento, fica em amarelo.
const assemblyPending = value =>
  /a definir|ainda n[ãa]o or[çc]ad|pendente|a confirmar/i.test(
    String(value || '')
  );

const clampHelpers = value => {
  const parsed = Number.parseInt(value, 10);
  if (!Number.isFinite(parsed)) return 0;
  return Math.min(99, Math.max(0, parsed));
};

const savedProfile = computed(() => {
  const attributes = props.contact?.custom_attributes || {};
  return attributes[PROFILE_KEY] || attributes.rottaMoveProfile || {};
});

const additionalAttributes = computed(
  () => props.contact?.additional_attributes || {}
);

const whatsappLastSeen = computed(() => {
  const attributes = additionalAttributes.value;
  return (
    attributes.rotta_uazapi_last_seen_at ||
    attributes.rotta_uazapi_last_seen ||
    ''
  );
});

const formatDate = value => {
  if (!value) return 'Não informado';

  const raw = String(value).trim();
  const numeric = /^\d+(\.\d+)?$/.test(raw) ? Number(raw) : Number.NaN;
  const date = Number.isFinite(numeric)
    ? new Date(numeric > 1_000_000_000_000 ? numeric : numeric * 1000)
    : new Date(raw);

  if (Number.isNaN(date.getTime())) return 'Não informado';

  return new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    dateStyle: 'short',
    timeStyle: 'short',
    hour12: false,
  }).format(date);
};

const loadProfile = () => {
  const profile = savedProfile.value || {};
  Object.assign(form, createEmptyProfile(), profile, {
    helpers_origin: clampHelpers(profile.helpers_origin),
    helpers_destination: clampHelpers(profile.helpers_destination),
  });
  isDirty.value = false;
};

watch(() => [props.contact?.id, savedProfile.value], loadProfile, {
  immediate: true,
  deep: true,
});

const markDirty = () => {
  isDirty.value = true;
};

const changeHelpers = (field, delta) => {
  form[field] = clampHelpers(form[field] + delta);
  markDirty();
};

const normalisedProfile = () => ({
  origin: form.origin.trim(),
  destination: form.destination.trim(),
  origin_address: String(form.origin_address || '').trim(),
  destination_address: String(form.destination_address || '').trim(),
  move_date: form.move_date,
  collection_window: String(form.collection_window || '').trim(),
  budget_value: form.budget_value.trim(),
  driver_value: String(form.driver_value || '').trim(),
  items: form.items.trim(),
  observations: form.observations.trim(),
  helpers_origin: clampHelpers(form.helpers_origin),
  helpers_destination: clampHelpers(form.helpers_destination),
  assembly_items: form.assembly_items.trim(),
  disassembly_items: form.disassembly_items.trim(),
});

const save = async () => {
  if (!props.contact?.id || isSaving.value || !isDirty.value) return;

  isSaving.value = true;
  try {
    await store.dispatch('contacts/update', {
      id: props.contact.id,
      customAttributes: {
        [PROFILE_KEY]: normalisedProfile(),
      },
    });
    isDirty.value = false;
    useAlert('Perfil da mudança salvo.');
  } catch (error) {
    useAlert(error.message || 'Não foi possível salvar o perfil da mudança.');
  } finally {
    isSaving.value = false;
  }
};

const fillWithAi = async () => {
  if (!props.contact?.id || !props.conversationId || isFillingWithAi.value)
    return;
  if (isDirty.value) {
    useAlert('Salve as alterações manuais antes de usar a IA.');
    return;
  }

  const contactId = props.contact.id;
  const conversationId = props.conversationId;
  isFillingWithAi.value = true;
  try {
    const response = await ConversationAiAPI.profile(conversationId);
    const payload = response.data || {};
    if (
      props.contact?.id !== contactId ||
      props.conversationId !== conversationId
    )
      return;
    if (payload.profile && !isDirty.value) {
      Object.assign(form, createEmptyProfile(), payload.profile);
    }
    if (payload.contact && payload.profile) {
      const latestContact = store.getters['contacts/getContact'](contactId);
      await store.dispatch('contacts/updateContact', {
        ...props.contact,
        ...latestContact,
        ...payload.contact,
        custom_attributes: {
          ...(latestContact?.custom_attributes ||
            props.contact.custom_attributes),
          [PROFILE_KEY]: payload.profile,
        },
      });
    }
    if (payload.partial) {
      useAlert(
        'Confira os dados recuperados e os campos que ficaram em branco.'
      );
    } else {
      useAlert(
        payload.changed_fields?.length || payload.contact_name_changed
          ? 'Perfil preenchido e salvo pela IA.'
          : 'Nenhuma informação nova com evidência foi encontrada.'
      );
    }
  } catch (error) {
    useAlert(
      error.response?.data?.error ||
        'Não foi possível preencher o perfil com IA. Tente novamente ou preencha os campos manualmente.'
    );
  } finally {
    isFillingWithAi.value = false;
  }
};
</script>

<template>
  <section
    class="rotta-contact-profile"
    aria-labelledby="rotta-contact-profile-title"
  >
    <div class="rotta-contact-profile__header">
      <div>
        <h3 id="rotta-contact-profile-title">Perfil da mudança</h3>
        <p>Dados operacionais deste contato.</p>
      </div>
      <button
        type="button"
        class="rotta-contact-profile__ai"
        aria-label="Preencher perfil da mudança com IA"
        title="Ler a conversa e preencher o perfil com IA"
        :disabled="isFillingWithAi || !contact.id || !conversationId"
        :aria-busy="isFillingWithAi"
        @click="fillWithAi"
      >
        <span class="i-lucide-sparkles size-4" aria-hidden="true" />
        <span>{{
          isFillingWithAi ? 'Lendo conversa…' : 'Preencher com IA'
        }}</span>
      </button>
    </div>

    <form
      class="rotta-contact-profile__form"
      @submit.prevent="save"
      @input="markDirty"
    >
      <div class="rotta-contact-profile__grid">
        <label class="rotta-contact-profile__field">
          <span>Origem</span>
          <input
            v-model="form.origin"
            type="text"
            placeholder="Cidade/UF"
            autocomplete="address-level2"
          />
        </label>
        <label class="rotta-contact-profile__field">
          <span>Destino</span>
          <input
            v-model="form.destination"
            type="text"
            placeholder="Cidade/UF"
            autocomplete="address-level2"
          />
        </label>
        <label class="rotta-contact-profile__field">
          <span>Data da mudança</span>
          <input
            v-model="form.move_date"
            type="text"
            placeholder="Ex.: 25/10/2026"
          />
        </label>
        <label class="rotta-contact-profile__field">
          <span>Valor</span>
          <input
            v-model="form.budget_value"
            type="text"
            inputmode="decimal"
            placeholder="R$ 2.500,00"
          />
        </label>
        <label class="rotta-contact-profile__field">
          <span>Valor do motorista</span>
          <input
            v-model="form.driver_value"
            type="text"
            inputmode="decimal"
            placeholder="R$ 1.800,00"
            title="Valor fechado com o motorista. Fica só no chat: não vai para o contrato nem para o inventário."
          />
        </label>
      </div>
      <p class="rotta-contact-profile__hint">
        O valor do motorista fica só aqui no chat. Não aparece no contrato nem
        no inventário.
      </p>
      <div class="rotta-contact-profile__maps">
        <GoogleMapsButton
          :origin="mapOrigin"
          :destination="mapDestination"
          :title="contact.name"
          label="Ver rota no Google Maps"
        />
      </div>

      <div class="rotta-contact-profile__field">
        <label for="rotta-origin-address">Endereço completo de coleta</label>
        <div class="rotta-contact-profile__with-map">
          <input
            id="rotta-origin-address"
            v-model="form.origin_address"
            type="text"
            placeholder="Rua, número, complemento, bairro, cidade/UF, CEP"
            autocomplete="off"
          />
          <GoogleMapsButton
            variant="icon"
            :origin="mapOrigin"
            :title="`Coleta · ${contact.name || ''}`"
          />
        </div>
      </div>
      <div class="rotta-contact-profile__field">
        <label for="rotta-destination-address">
          Endereço completo de entrega
        </label>
        <div class="rotta-contact-profile__with-map">
          <input
            id="rotta-destination-address"
            v-model="form.destination_address"
            type="text"
            placeholder="Rua, número, complemento, bairro, cidade/UF, CEP"
            autocomplete="off"
          />
          <GoogleMapsButton
            variant="icon"
            :destination="mapDestination"
            :title="`Entrega · ${contact.name || ''}`"
          />
        </div>
      </div>
      <label class="rotta-contact-profile__field">
        <span>Janela de coleta</span>
        <input
          v-model="form.collection_window"
          type="text"
          placeholder="Ex.: entre 27 e 31/12, ou só no dia 29/12"
          autocomplete="off"
        />
      </label>

      <label class="rotta-contact-profile__field">
        <span>Lista de itens</span>
        <textarea
          v-model="form.items"
          rows="3"
          placeholder="Móveis, caixas e demais itens da mudança"
        />
      </label>

      <section
        class="rotta-contact-profile__services"
        aria-labelledby="rotta-contact-services-title"
      >
        <div class="rotta-contact-profile__section-heading">
          <div>
            <h4 id="rotta-contact-services-title">Serviços</h4>
            <p>Ajudantes e itens de montagem.</p>
          </div>
        </div>

        <div class="rotta-contact-profile__helpers">
          <div class="rotta-contact-profile__helper">
            <span>Ajudantes na origem</span>
            <div class="rotta-contact-profile__stepper">
              <button
                type="button"
                aria-label="Diminuir ajudantes na origem"
                :disabled="form.helpers_origin === 0"
                @click="changeHelpers('helpers_origin', -1)"
              >
                <span class="i-lucide-minus size-4" aria-hidden="true" />
              </button>
              <output aria-live="polite">{{ form.helpers_origin }}</output>
              <button
                type="button"
                aria-label="Aumentar ajudantes na origem"
                @click="changeHelpers('helpers_origin', 1)"
              >
                <span class="i-lucide-plus size-4" aria-hidden="true" />
              </button>
            </div>
          </div>

          <div class="rotta-contact-profile__helper">
            <span>Ajudantes no destino</span>
            <div class="rotta-contact-profile__stepper">
              <button
                type="button"
                aria-label="Diminuir ajudantes no destino"
                :disabled="form.helpers_destination === 0"
                @click="changeHelpers('helpers_destination', -1)"
              >
                <span class="i-lucide-minus size-4" aria-hidden="true" />
              </button>
              <output aria-live="polite">{{ form.helpers_destination }}</output>
              <button
                type="button"
                aria-label="Aumentar ajudantes no destino"
                @click="changeHelpers('helpers_destination', 1)"
              >
                <span class="i-lucide-plus size-4" aria-hidden="true" />
              </button>
            </div>
          </div>
        </div>

        <div class="rotta-contact-profile__grid">
          <label
            class="rotta-contact-profile__field"
            :class="{ 'is-pending': assemblyPending(form.disassembly_items) }"
          >
            <span>Desmontar na origem</span>
            <textarea
              v-model="form.disassembly_items"
              rows="3"
              placeholder="Um móvel por linha"
            />
            <small v-if="assemblyPending(form.disassembly_items)">
              Falta dizer quais móveis ou orçar o pedido novo.
            </small>
          </label>
          <label
            class="rotta-contact-profile__field"
            :class="{ 'is-pending': assemblyPending(form.assembly_items) }"
          >
            <span>Montar no destino</span>
            <textarea
              v-model="form.assembly_items"
              rows="3"
              placeholder="Um móvel por linha"
            />
            <small v-if="assemblyPending(form.assembly_items)">
              Falta dizer quais móveis ou orçar o pedido novo.
            </small>
          </label>
        </div>
      </section>

      <label class="rotta-contact-profile__field">
        <span>Observações</span>
        <textarea
          v-model="form.observations"
          rows="3"
          placeholder="Informações importantes sobre o contato"
        />
      </label>

      <div class="rotta-contact-profile__footer">
        <span v-if="isDirty" class="rotta-contact-profile__dirty">
          Alterações não salvas
        </span>
        <span v-else class="rotta-contact-profile__saved">
          Sincronizado com o contato
        </span>
        <button
          type="submit"
          class="rotta-contact-profile__save"
          :disabled="!isDirty || isSaving || !contact.id"
          :aria-busy="isSaving"
        >
          {{ isSaving ? 'Salvando…' : 'Salvar perfil' }}
        </button>
      </div>
    </form>

    <section
      class="rotta-contact-profile__activity"
      aria-labelledby="rotta-contact-activity-title"
    >
      <div class="rotta-contact-profile__section-heading">
        <div>
          <h4 id="rotta-contact-activity-title">Informações do contato</h4>
          <p>Dados registrados pelo Chatwoot e pela UAZAPI.</p>
        </div>
      </div>
      <dl class="rotta-contact-profile__metadata">
        <div>
          <dt>Primeiro contato registrado</dt>
          <dd>{{ formatDate(contact.created_at) }}</dd>
        </div>
        <div>
          <dt>Última atividade registrada</dt>
          <dd>{{ formatDate(contact.last_activity_at) }}</dd>
        </div>
        <div>
          <dt>Última visualização no WhatsApp</dt>
          <dd>{{ formatDate(whatsappLastSeen) }}</dd>
        </div>
      </dl>
    </section>
  </section>
</template>

<style scoped>
/* Inset grouped form: soft filled fields, hairline sections, one accent. */
.rotta-contact-profile {
  margin: 0 1rem 1rem;
  overflow: hidden;
  container-type: inline-size;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
  box-shadow: 0 1px 2px rgb(15 23 42 / 0.04);
}

.rotta-contact-profile__header,
.rotta-contact-profile__section-heading,
.rotta-contact-profile__footer,
.rotta-contact-profile__helper {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
}

.rotta-contact-profile__header {
  padding: 0.875rem 0.875rem 0.75rem 1rem;
}

.rotta-contact-profile__ai {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.35rem;
  height: 2rem;
  padding: 0 0.8rem;
  @apply text-n-brand;
  background: rgb(var(--brand) / 0.1);
  border: 0;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-contact-profile__ai:hover:not(:disabled) {
  background: rgb(var(--brand) / 0.18);
}

.rotta-contact-profile__ai:active:not(:disabled) {
  transform: scale(0.97);
}

.rotta-contact-profile__ai:disabled {
  cursor: progress;
  opacity: 0.6;
}

.rotta-contact-profile__header h3,
.rotta-contact-profile__section-heading h4 {
  margin: 0;
  @apply text-n-slate-12;
  font-weight: 600;
  letter-spacing: -0.01em;
}

.rotta-contact-profile__header h3 {
  font-size: 0.9375rem;
}

.rotta-contact-profile__section-heading h4 {
  font-size: 0.8125rem;
}

.rotta-contact-profile__header p,
.rotta-contact-profile__section-heading p {
  margin: 0.125rem 0 0;
  @apply text-n-slate-10;
  font-size: 0.75rem;
  line-height: 1.35;
}

.rotta-contact-profile__form,
.rotta-contact-profile__activity {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0.25rem 1rem 1rem;
}

.rotta-contact-profile__grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.75rem;
}

.rotta-contact-profile__maps {
  display: flex;
  margin: 0.25rem 0 0.5rem;
}

.rotta-contact-profile__with-map {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.rotta-contact-profile__field {
  display: flex;
  flex-direction: column;
  min-width: 0;
  gap: 0.3rem;
}

.rotta-contact-profile__field > span,
.rotta-contact-profile__field > label,
.rotta-contact-profile__helper > span,
.rotta-contact-profile__metadata dt {
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 500;
}

.rotta-contact-profile__field input,
.rotta-contact-profile__field textarea {
  width: 100%;
  min-width: 0;
  margin: 0;
  padding: 0.55rem 0.7rem;
  @apply text-n-slate-12 bg-n-alpha-1;
  border: 1px solid transparent;
  border-radius: 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  transition:
    background-color 0.15s ease,
    border-color 0.15s ease,
    box-shadow 0.15s ease;
}

.rotta-contact-profile__field input {
  height: 2.375rem;
}

.rotta-contact-profile__field input::placeholder,
.rotta-contact-profile__field textarea::placeholder {
  @apply text-n-slate-9;
}

.rotta-contact-profile__field input:hover,
.rotta-contact-profile__field textarea:hover {
  @apply bg-n-alpha-2;
}

.rotta-contact-profile__field textarea {
  min-height: 4.5rem;
  resize: vertical;
}

.rotta-contact-profile__field.is-pending textarea {
  background: rgb(245 176 66 / 0.14);
  border-color: rgb(214 148 40 / 0.55);
}

.rotta-contact-profile__field.is-pending > span,
.rotta-contact-profile__field > small {
  color: rgb(168 104 18);
}

.rotta-contact-profile__field > small {
  font-size: 0.6875rem;
  line-height: 1.3;
}

:global(.dark) .rotta-contact-profile__field.is-pending > span,
:global(.dark) .rotta-contact-profile__field > small {
  color: rgb(240 190 110);
}

.rotta-contact-profile__field input:focus,
.rotta-contact-profile__field textarea:focus {
  @apply bg-n-solid-1;
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rotta-contact-profile__services,
.rotta-contact-profile__activity {
  @apply border-t border-n-weak;
}

.rotta-contact-profile__services {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  padding-top: 0.875rem;
}

.rotta-contact-profile__helpers {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  @apply bg-n-alpha-1;
  border-radius: 0.625rem;
}

.rotta-contact-profile__helper {
  min-height: 2.75rem;
  padding: 0.375rem 0.5rem 0.375rem 0.75rem;
}

.rotta-contact-profile__helper + .rotta-contact-profile__helper {
  @apply border-t border-n-weak;
}

.rotta-contact-profile__helper > span {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 400;
}

/* One capsule, like a system stepper: − | count | + */
.rotta-contact-profile__stepper {
  display: inline-flex;
  align-items: center;
  overflow: hidden;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 999px;
}

.rotta-contact-profile__stepper button {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 1.875rem;
  @apply text-n-slate-12;
  background: transparent;
  border: 0;
  cursor: pointer;
  transition: background-color 0.12s ease;
}

.rotta-contact-profile__stepper button:hover:not(:disabled) {
  @apply bg-n-alpha-2;
}

.rotta-contact-profile__stepper button:active:not(:disabled) {
  @apply bg-n-alpha-3;
}

.rotta-contact-profile__stepper button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -2px;
}

.rotta-contact-profile__stepper button:disabled {
  cursor: not-allowed;
  opacity: 0.35;
}

.rotta-contact-profile__stepper output {
  display: grid;
  min-width: 1.75rem;
  place-items: center;
  @apply text-n-slate-12 border-x border-n-weak;
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
  font-weight: 600;
  line-height: 1.875rem;
}

.rotta-contact-profile__footer {
  padding-top: 0.125rem;
}

.rotta-contact-profile__dirty,
.rotta-contact-profile__saved {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  @apply text-n-slate-10;
  font-size: 0.75rem;
}

.rotta-contact-profile__dirty::before,
.rotta-contact-profile__saved::before {
  content: '';
  width: 0.4375rem;
  height: 0.4375rem;
  border-radius: 999px;
  background: #22a06b;
}

.rotta-contact-profile__dirty {
  color: #b45309;
}

.rotta-contact-profile__dirty::before {
  background: #f59e0b;
}

.rotta-contact-profile__save {
  height: 2.125rem;
  padding: 0 1rem;
  color: #fff;
  background: rgb(var(--brand));
  border: 0;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-contact-profile__save:hover:not(:disabled) {
  background: rgb(var(--blue-10));
}

.rotta-contact-profile__save:active:not(:disabled) {
  transform: scale(0.98);
}

.rotta-contact-profile__save:disabled {
  cursor: not-allowed;
  @apply text-n-slate-10 bg-n-alpha-2;
}

.rotta-contact-profile__ai:focus-visible,
.rotta-contact-profile__save:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-contact-profile__activity {
  gap: 0.625rem;
  padding-top: 0.875rem;
}

.rotta-contact-profile__metadata {
  display: grid;
  grid-template-columns: 1fr;
  gap: 0.5rem;
  margin: 0;
}

.rotta-contact-profile__metadata div {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 0.75rem;
}

.rotta-contact-profile__metadata dt {
  @apply text-n-slate-10;
  font-weight: 400;
}

.rotta-contact-profile__metadata dd {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  text-align: right;
}

/* The side panel is narrow on most screens: the pairs stack before the
   placeholders get cut. */
@container (max-width: 24rem) {
  .rotta-contact-profile__grid {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 24rem) {
  .rotta-contact-profile__grid {
    grid-template-columns: 1fr;
  }

  .rotta-contact-profile__metadata div {
    align-items: flex-start;
    flex-direction: column;
    gap: 0.15rem;
  }

  .rotta-contact-profile__metadata dd {
    text-align: left;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-contact-profile__ai,
  .rotta-contact-profile__save,
  .rotta-contact-profile__stepper button,
  .rotta-contact-profile__field input,
  .rotta-contact-profile__field textarea {
    transition: none;
  }
}
</style>

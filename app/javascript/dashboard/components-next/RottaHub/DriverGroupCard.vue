<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { useRottaWhatsApp } from 'dashboard/composables/useRottaWhatsApp';
import { useStore } from 'dashboard/composables/store';
import {
  defaultWelcome,
  fillWelcome,
  savedWelcome,
  saveWelcome,
  welcomeToTemplate,
  formatMoney,
  groupJob,
  groupLink,
  groupName,
  normalizePhone,
  parseMoney,
  TEAM,
} from 'dashboard/helper/driverGroup';
import extensionZip from 'dashboard/assets/rotta-wa/rotta-controller-whatsapp.zip?url';

// "Grupo no WhatsApp": the driver, Kelvin and Caio, created from the agent's
// own WhatsApp Web by the "Rotta Controller WhatsApp" extension.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  driverPhone: { type: String, default: '' },
  driverName: { type: String, default: '' },
  startOpen: { type: Boolean, default: true },
});

const { t } = useI18n();
const { version, createGroup } = useRottaWhatsApp();

const open = ref(props.startOpen);
const guideRef = ref(null);
const profile = computed(
  () =>
    props.contact?.custom_attributes?.rotta_move_profile ||
    props.contact?.custom_attributes?.rottaMoveProfile ||
    {}
);
const origin = computed(() => profile.value.origin || '');
const destination = computed(() => profile.value.destination || '');

const store = useStore();
const value = ref(formatMoney(profile.value.driver_value) || '');
// Um valor só: o que entra aqui vai para o perfil da mudança, e o do perfil
// (ou de outra tela) aparece aqui enquanto você não está digitando.
const valueFocused = ref(false);
const valueSaved = ref('');
watch(
  () => profile.value.driver_value,
  next => {
    if (valueFocused.value) return;
    const formatted = formatMoney(next) || '';
    if (formatted && formatted !== value.value) value.value = formatted;
  }
);
const saveDriverValue = async amount => {
  const contactId = props.contact?.id;
  if (!contactId || !amount) return;
  const formatted = formatMoney(amount);
  if (formatMoney(profile.value.driver_value) === formatted) return;
  valueSaved.value = 'saving';
  try {
    await store.dispatch('contacts/update', {
      id: contactId,
      customAttributes: {
        rotta_move_profile: { ...profile.value, driver_value: formatted },
      },
    });
    valueSaved.value = 'saved';
  } catch (error) {
    valueSaved.value = 'error';
  }
};
const nameEdited = ref(false);
const name = ref('');
// The saved welcome (edited once, used for every group) wins over the
// default; the driver's name and the cities are filled in for this group.
const welcomeTemplate = ref(savedWelcome());
const welcomeEdited = ref(Boolean(welcomeTemplate.value));
const welcome = ref('');
const welcomeContext = computed(() => ({
  driverName: props.driverName,
  origin: origin.value,
  destination: destination.value,
}));

const suggestedName = computed(() =>
  groupName({
    origin: origin.value,
    destination: destination.value,
    value: value.value,
  })
);
const suggestedWelcome = computed(() =>
  defaultWelcome({
    driverName: props.driverName,
    origin: origin.value,
    destination: destination.value,
  })
);
watch(
  suggestedName,
  next => {
    if (!nameEdited.value) name.value = next;
  },
  { immediate: true }
);
watch(
  [suggestedWelcome, welcomeContext],
  ([next]) => {
    welcome.value = welcomeTemplate.value
      ? fillWelcome(welcomeTemplate.value, welcomeContext.value)
      : next;
  },
  { immediate: true }
);
const welcomeSaved = ref(false);
let welcomeSaveTimer = null;
const onWelcomeInput = () => {
  welcomeEdited.value = true;
  welcomeTemplate.value = welcomeToTemplate(
    welcome.value,
    welcomeContext.value
  );
  clearTimeout(welcomeSaveTimer);
  welcomeSaveTimer = setTimeout(() => {
    saveWelcome(welcomeTemplate.value);
    welcomeSaved.value = true;
  }, 500);
};

const phone = computed(() => normalizePhone(props.driverPhone));
const money = computed(() => parseMoney(value.value));
const installed = computed(() => Boolean(version.value));
const people = computed(() => [
  {
    key: 'driver',
    label: t('ROTTA_HUB.GROUP.DRIVER'),
    phone: phone.value,
    missing: !phone.value,
  },
  ...TEAM.map(person => ({
    key: person.label,
    label: person.label,
    phone: person.phone,
  })),
]);

const job = computed(() =>
  groupJob({
    name: name.value,
    driverPhone: props.driverPhone,
    driverName: props.driverName,
    welcome: welcome.value,
  })
);
const blocker = computed(() => {
  if (!phone.value) return t('ROTTA_HUB.GROUP.NEED_PHONE');
  if (!money.value) return t('ROTTA_HUB.GROUP.NEED_VALUE');
  if (!name.value.trim()) return t('ROTTA_HUB.GROUP.NEED_NAME');
  return '';
});

// Progress of the request, as the extension reports it.
const run = ref(null);
let silenceTimer = null;
const busy = computed(
  () => run.value && !['done', 'error'].includes(run.value.status)
);
const stepText = computed(() => {
  const status = run.value?.status;
  if (!status || status === 'done') return '';
  if (status === 'error') return run.value.error || t('ROTTA_HUB.GROUP.FAILED');
  return t(`ROTTA_HUB.GROUP.STEP.${status.toUpperCase()}`);
});

const formatPhone = digits => {
  const local = String(digits || '').replace(/^55/, '');
  if (local.length < 10) return local;
  const ddd = local.slice(0, 2);
  const rest = local.slice(2);
  return `(${ddd}) ${rest.slice(0, rest.length - 4)}-${rest.slice(-4)}`;
};

const create = () => {
  if (blocker.value || busy.value || !installed.value) return;
  clearTimeout(silenceTimer);
  saveDriverValue(money.value);
  run.value = { status: 'sent' };
  createGroup(job.value, update => {
    run.value = update;
    if (update.status !== 'sent') clearTimeout(silenceTimer);
  });
  silenceTimer = setTimeout(() => {
    if (run.value?.status === 'sent') {
      run.value = { status: 'error', error: t('ROTTA_HUB.GROUP.NO_ANSWER') };
    }
  }, 8000);
};

const copied = ref('');
let copiedTimer = null;
const copy = async (text, key) => {
  try {
    await navigator.clipboard.writeText(text);
    copied.value = key;
    clearTimeout(copiedTimer);
    copiedTimer = setTimeout(() => {
      copied.value = '';
    }, 2000);
  } catch (error) {
    copied.value = '';
  }
};
const copyLink = () => {
  if (blocker.value) return;
  copy(groupLink(job.value), 'link');
};

const onValueBlur = () => {
  valueFocused.value = false;
  if (!money.value) return;
  value.value = formatMoney(money.value);
  saveDriverValue(money.value);
};
const resetName = () => {
  nameEdited.value = false;
  name.value = suggestedName.value;
};
const resetWelcome = () => {
  clearTimeout(welcomeSaveTimer);
  welcomeEdited.value = false;
  welcomeSaved.value = false;
  welcomeTemplate.value = '';
  saveWelcome('');
  welcome.value = suggestedWelcome.value;
};

onBeforeUnmount(() => {
  if (welcomeSaveTimer) {
    clearTimeout(welcomeSaveTimer);
    if (welcomeEdited.value) saveWelcome(welcomeTemplate.value);
  }
  clearTimeout(silenceTimer);
  clearTimeout(copiedTimer);
});
</script>

<template>
  <section class="rotta-group flex min-w-0 flex-col">
    <button
      type="button"
      class="flex w-full min-w-0 items-center gap-3 rounded-xl p-4 text-start outline-none focus-visible:ring-2 focus-visible:ring-n-brand"
      :aria-expanded="open"
      @click="open = !open"
    >
      <span class="rotta-group__tile" aria-hidden="true">
        <span class="i-ph-whatsapp-logo-fill size-[18px]" />
      </span>
      <span class="min-w-0 flex-1">
        <span class="flex flex-wrap items-center gap-x-2 gap-y-1">
          <span class="whitespace-nowrap text-sm font-semibold text-n-slate-12">
            {{ t('ROTTA_HUB.GROUP.TITLE') }}
          </span>
          <span
            class="flex shrink-0 items-center gap-1 rounded-full px-2 py-0.5 text-xs font-medium"
            :class="
              installed
                ? 'bg-n-teal-3 text-n-teal-11'
                : 'bg-n-amber-3 text-n-amber-11'
            "
          >
            <span
              class="size-3.5"
              :class="installed ? 'i-lucide-check' : 'i-lucide-puzzle'"
              aria-hidden="true"
            />
            {{
              installed
                ? t('ROTTA_HUB.GROUP.EXT_ON')
                : t('ROTTA_HUB.GROUP.EXT_OFF')
            }}
          </span>
        </span>
        <span class="mt-0.5 block text-xs text-n-slate-11">
          {{ t('ROTTA_HUB.GROUP.SUBTITLE') }}
        </span>
      </span>
      <span
        class="i-lucide-chevron-down size-4 shrink-0 text-n-slate-10 transition-transform motion-reduce:transition-none"
        :class="{ 'rotate-180': open }"
        aria-hidden="true"
      />
    </button>

    <div v-if="open" class="flex min-w-0 flex-col gap-4 px-4 pb-4">
      <div
        v-if="!installed"
        class="flex flex-col gap-2 rounded-lg bg-n-amber-2 p-3 ring-1 ring-inset ring-n-amber-5"
      >
        <p class="m-0 text-sm leading-relaxed text-n-slate-12">
          {{ t('ROTTA_HUB.GROUP.EXT_HINT') }}
        </p>
        <div class="flex flex-wrap gap-2">
          <a
            :href="extensionZip"
            download="rotta-controller-whatsapp.zip"
            class="inline-flex h-8 items-center gap-1.5 rounded-lg bg-n-brand px-3 text-sm font-medium text-white no-underline hover:brightness-110 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand"
          >
            <span class="i-lucide-download size-4" aria-hidden="true" />
            {{ t('ROTTA_HUB.GROUP.DOWNLOAD') }}
          </a>
          <Button
            type="button"
            variant="faded"
            color="slate"
            size="sm"
            icon="i-lucide-circle-help"
            :label="t('ROTTA_HUB.GROUP.HOW')"
            @click="guideRef?.open()"
          />
        </div>
      </div>

      <div class="flex min-w-0 flex-col gap-3">
        <label class="flex min-w-0 flex-col gap-1">
          <span
            class="flex items-center justify-between text-xs text-n-slate-11"
          >
            {{ t('ROTTA_HUB.GROUP.NAME') }}
            <button
              v-if="nameEdited"
              type="button"
              class="text-xs text-n-brand hover:underline"
              @click="resetName"
            >
              {{ t('ROTTA_HUB.GROUP.RESET') }}
            </button>
          </span>
          <input
            v-model="name"
            type="text"
            maxlength="100"
            class="rotta-group-input !mb-0"
            @input="nameEdited = true"
          />
        </label>
        <label class="flex min-w-0 flex-col gap-1">
          <span class="text-xs text-n-slate-11">
            {{ t('ROTTA_HUB.GROUP.VALUE') }}
          </span>
          <input
            v-model="value"
            type="text"
            inputmode="decimal"
            class="rotta-group-input !mb-0 max-w-[12rem] tabular-nums"
            :placeholder="t('ROTTA_HUB.GROUP.VALUE_PLACEHOLDER')"
            :aria-invalid="!money"
            @focus="valueFocused = true"
            @blur="onValueBlur"
          />
          <span
            v-if="valueSaved"
            class="text-xs"
            :class="
              valueSaved === 'error' ? 'text-n-ruby-11' : 'text-n-slate-10'
            "
            role="status"
          >
            {{
              valueSaved === 'saving'
                ? 'Salvando no perfil…'
                : valueSaved === 'saved'
                  ? 'Salvo no perfil do cliente: aparece no perfil e no inventário.'
                  : 'Não salvou no perfil. Tente de novo.'
            }}
          </span>
        </label>
      </div>

      <div class="flex min-w-0 flex-col gap-1.5">
        <span class="text-xs text-n-slate-11">
          {{ t('ROTTA_HUB.GROUP.PEOPLE') }}
        </span>
        <ul class="m-0 flex list-none flex-wrap gap-1.5 p-0">
          <li
            v-for="person in people"
            :key="person.key"
            class="flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs ring-1 ring-inset"
            :class="
              person.missing
                ? 'bg-n-ruby-2 text-n-ruby-11 ring-n-ruby-5'
                : 'bg-n-solid-2 text-n-slate-12 ring-n-weak'
            "
          >
            <span class="font-medium">{{ person.label }}</span>
            <span class="tabular-nums text-n-slate-11">
              {{
                person.missing
                  ? t('ROTTA_HUB.GROUP.NO_PHONE')
                  : formatPhone(person.phone)
              }}
            </span>
          </li>
        </ul>
        <p class="m-0 text-xs text-n-slate-10">
          {{ t('ROTTA_HUB.GROUP.PEOPLE_NOTE') }}
        </p>
      </div>

      <label class="flex min-w-0 flex-col gap-1">
        <span class="flex items-center justify-between text-xs text-n-slate-11">
          {{ t('ROTTA_HUB.GROUP.WELCOME') }}
          <button
            v-if="welcomeEdited"
            type="button"
            class="text-xs text-n-brand hover:underline"
            @click="resetWelcome"
          >
            {{ t('ROTTA_HUB.GROUP.RESET') }}
          </button>
        </span>
        <textarea
          v-model="welcome"
          rows="5"
          maxlength="4000"
          class="rotta-group-input !mb-0 !h-auto resize-y leading-relaxed"
          @input="onWelcomeInput"
        />
        <span class="text-xs text-n-slate-10" role="status">
          {{
            welcomeEdited
              ? t('ROTTA_HUB.GROUP.WELCOME_SAVED')
              : t('ROTTA_HUB.GROUP.WELCOME_HINT')
          }}
        </span>
      </label>

      <div
        v-if="run?.status === 'done'"
        role="status"
        class="flex flex-col gap-2 rounded-lg bg-n-teal-2 p-3 ring-1 ring-inset ring-n-teal-5"
      >
        <p class="m-0 text-sm font-semibold text-n-teal-12">
          {{ t('ROTTA_HUB.GROUP.DONE', { name: run.name || name }) }}
        </p>
        <p v-if="run.invited?.length" class="m-0 text-xs text-n-slate-12">
          {{ t('ROTTA_HUB.GROUP.INVITED', { names: run.invited.join(', ') }) }}
        </p>
        <p v-if="run.missing?.length" class="m-0 text-xs text-n-ruby-11">
          {{ t('ROTTA_HUB.GROUP.MISSING', { names: run.missing.join(', ') }) }}
        </p>
        <p
          v-if="welcome && run.welcomeSent === false"
          class="m-0 text-xs text-n-amber-11"
        >
          {{ t('ROTTA_HUB.GROUP.WELCOME_FAILED') }}
        </p>
        <div v-if="run.link" class="flex flex-wrap gap-2">
          <Button
            type="button"
            size="sm"
            color="teal"
            icon="i-lucide-copy"
            :label="
              copied === 'invite'
                ? t('ROTTA_HUB.GROUP.COPIED')
                : t('ROTTA_HUB.GROUP.COPY_INVITE')
            "
            @click="copy(run.link, 'invite')"
          />
        </div>
      </div>

      <p
        v-else-if="stepText"
        role="status"
        class="m-0 flex items-start gap-2 text-sm"
        :class="run?.status === 'error' ? 'text-n-ruby-11' : 'text-n-slate-11'"
      >
        <span
          v-if="busy"
          class="i-lucide-loader-circle mt-0.5 size-4 shrink-0 motion-safe:animate-spin"
          aria-hidden="true"
        />
        {{ stepText }}
      </p>
      <p v-else-if="blocker" class="m-0 text-xs text-n-amber-11" role="status">
        {{ blocker }}
      </p>

      <div class="flex flex-col-reverse gap-2 sm:flex-row sm:items-center">
        <Button
          type="button"
          variant="faded"
          color="slate"
          size="sm"
          icon="i-lucide-link"
          :label="
            copied === 'link'
              ? t('ROTTA_HUB.GROUP.COPIED')
              : t('ROTTA_HUB.GROUP.COPY_LINK')
          "
          :title="t('ROTTA_HUB.GROUP.COPY_LINK_HINT')"
          :disabled="Boolean(blocker)"
          @click="copyLink"
        />
        <Button
          type="button"
          color="teal"
          size="sm"
          icon="i-lucide-users-round"
          class="sm:ms-auto"
          :label="t('ROTTA_HUB.GROUP.CREATE')"
          :is-loading="busy"
          :disabled="Boolean(blocker) || !installed || busy"
          :title="installed ? '' : t('ROTTA_HUB.GROUP.EXT_OFF')"
          @click="create"
        />
      </div>
    </div>

    <Dialog
      ref="guideRef"
      :title="t('ROTTA_HUB.GROUP.GUIDE.TITLE')"
      :description="t('ROTTA_HUB.GROUP.GUIDE.DESCRIPTION')"
      width="md"
      :show-cancel-button="false"
      :confirm-button-label="t('ROTTA_HUB.GROUP.GUIDE.OK')"
      @confirm="guideRef?.close()"
    >
      <ol class="m-0 flex list-none flex-col gap-3 p-0">
        <li
          v-for="(step, index) in ['ONE', 'TWO', 'THREE', 'FOUR', 'FIVE']"
          :key="step"
          class="flex gap-3"
        >
          <span
            class="grid size-6 shrink-0 place-items-center rounded-full bg-n-brand text-xs font-semibold text-white"
            aria-hidden="true"
          >
            {{ index + 1 }}
          </span>
          <div class="min-w-0 text-sm leading-relaxed text-n-slate-12">
            <p class="m-0 font-medium">
              {{ t(`ROTTA_HUB.GROUP.GUIDE.${step}`) }}
            </p>
            <p class="m-0 text-xs text-n-slate-11">
              {{ t(`ROTTA_HUB.GROUP.GUIDE.${step}_HINT`) }}
            </p>
            <div v-if="step === 'TWO'" class="mt-1.5 flex flex-wrap gap-1.5">
              <button
                v-for="address in ['chrome://extensions', 'edge://extensions']"
                :key="address"
                type="button"
                class="inline-flex items-center gap-1 rounded-md bg-n-alpha-2 px-2 py-1 font-mono text-xs text-n-slate-12 hover:bg-n-alpha-3"
                @click="copy(address, address)"
              >
                <span class="i-lucide-copy size-3" aria-hidden="true" />
                {{ copied === address ? t('ROTTA_HUB.GROUP.COPIED') : address }}
              </button>
            </div>
            <a
              v-if="step === 'ONE'"
              :href="extensionZip"
              download="rotta-controller-whatsapp.zip"
              class="mt-1.5 inline-flex items-center gap-1 text-xs font-medium text-n-brand"
            >
              <span class="i-lucide-download size-3.5" aria-hidden="true" />
              {{ t('ROTTA_HUB.GROUP.DOWNLOAD') }}
            </a>
          </div>
        </li>
      </ol>
    </Dialog>
  </section>
</template>

<style scoped>
/* Formulário no estilo dos Ajustes do iPhone: campos preenchidos, sem borda. */
.rotta-group {
  @apply bg-n-solid-1;
  border-radius: 0.875rem;
  box-shadow:
    0 0 0 1px rgb(15 23 42 / 0.06),
    0 1px 2px rgb(15 23 42 / 0.05);
}

:global(.dark .rotta-group) {
  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.08);
}

.rotta-group__tile {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #4cc764, #2fa84a);
  border-radius: 0.6rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.rotta-group :deep(.rotta-group-input) {
  min-height: 2.25rem;
  padding: 0.5rem 0.7rem !important;
  border: 0 !important;
  border-radius: 0.625rem !important;
  font-size: 0.875rem !important;
  background: rgb(118 118 128 / 0.1) !important;
  box-shadow: none !important;
  transition: box-shadow 160ms ease;
}

.rotta-group :deep(.rotta-group-input:focus) {
  outline: none;
  box-shadow: 0 0 0 3px rgb(10 132 255 / 0.35) !important;
}

.rotta-group :deep(.rotta-group-input[aria-invalid='true']) {
  box-shadow: 0 0 0 1.5px rgb(255 159 10 / 0.7) !important;
}

:global(.dark .rotta-group .rotta-group-input) {
  background: rgb(118 118 128 / 0.24) !important;
}
</style>

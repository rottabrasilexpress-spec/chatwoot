<script setup>
import { computed, h, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { useRottaWhatsApp } from 'dashboard/composables/useRottaWhatsApp';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { runPaymentJob } from 'dashboard/composables/usePaymentActions';
import RottaHubAPI from 'dashboard/api/rottaHub';
import {
  creatorFor,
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
  partnerOf,
  TEAM,
  whatsappParts,
} from 'dashboard/helper/driverGroup';
import { freightProfile, isPreviousMove } from 'dashboard/helper/rottaHubTrail';
import { shortPlace } from 'dashboard/helper/rottaRoute';
import { profileUpdate } from 'dashboard/helper/rottaProfileDraft';
import extensionZip from 'dashboard/assets/rotta-wa/rotta-controller-whatsapp.zip?url';

// "Grupo no WhatsApp": the driver, Kelvin and Caio, created from the agent's
// own WhatsApp Web by the "Rotta Controller WhatsApp" extension.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  // The freight it is about: a previous move keeps its own route and value.
  freightId: { type: String, default: '' },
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
    (isPreviousMove(props.contact, props.freightId) &&
      freightProfile(props.contact, props.freightId)) ||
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
const VALUE_TEXT = computed(() => ({
  saving: t('ROTTA_HUB.GROUP.VALUE_SAVING'),
  saved: t('ROTTA_HUB.GROUP.VALUE_SAVED'),
  error: t('ROTTA_HUB.GROUP.VALUE_ERROR'),
}));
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
  if (isPreviousMove(props.contact, props.freightId)) return;
  const formatted = formatMoney(amount);
  if (formatMoney(profile.value.driver_value) === formatted) return;
  valueSaved.value = 'saving';
  try {
    await store.dispatch('contacts/update', {
      id: contactId,
      customAttributes: profileUpdate(profile.value, {
        driver_value: formatted,
      }),
    });
    valueSaved.value = 'saved';
  } catch (error) {
    valueSaved.value = 'error';
  }
};
// Kelvin or Caio, always from the login. Only a shared login, which says
// nothing about the person, has to choose.
const currentUser = useMapGetter('getCurrentUser');
const chosenCreator = ref('');
const loginCreator = computed(() => creatorFor(currentUser.value?.name));
const creator = computed(() => loginCreator.value || chosenCreator.value);
const nameEdited = ref(false);
const name = ref('');
// The saved welcome (edited once, used for every group) wins over the
// default; the driver's name and the cities are filled in for this group.
const welcomeTemplate = ref(savedWelcome());
const welcomeEdited = ref(Boolean(welcomeTemplate.value));
const welcome = ref('');
const welcomeContext = computed(() => ({
  creator: creator.value,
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
    creator: creator.value,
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
let welcomeSaveTimer = null;
const keepWelcome = () => {
  welcomeEdited.value = true;
  welcomeTemplate.value = welcomeToTemplate(
    welcome.value,
    welcomeContext.value
  );
  clearTimeout(welcomeSaveTimer);
  welcomeSaveTimer = setTimeout(() => saveWelcome(welcomeTemplate.value), 500);
};

// The bubble shows the message as WhatsApp will; a click on it edits it.
const editing = ref(false);
const editor = ref(null);
const editWelcome = async () => {
  editing.value = true;
  await nextTick();
  editor.value?.focus();
};
const WelcomeText = () =>
  whatsappParts(welcome.value).map(part =>
    h(part.bold ? 'strong' : 'span', part.text)
  );

// "Reescrever com IA": the same content in other words, with a way back.
const rewriting = ref(false);
const rewriteError = ref('');
const beforeRewrite = ref('');
let lastStyle = '';
let alive = true;
const rewriteWelcome = async () => {
  if (rewriting.value || !welcome.value.trim()) return;
  const original = welcome.value;
  rewriting.value = true;
  rewriteError.value = '';
  editing.value = false;
  try {
    const result = await runPaymentJob(
      () =>
        RottaHubAPI.groupWelcome({
          text: original,
          creator: creator.value,
          places: [shortPlace(origin.value), shortPlace(destination.value)],
          avoid: lastStyle,
        }),
      () => alive
    );
    // Someone typed meanwhile: what the person wrote stays.
    if (!result?.text || welcome.value !== original) return;
    lastStyle = result.style || '';
    beforeRewrite.value = original;
    welcome.value = result.text;
    keepWelcome();
  } catch (error) {
    rewriteError.value =
      error?.response?.data?.error ||
      error?.message ||
      t('ROTTA_HUB.GROUP.REWRITE_FAILED');
  } finally {
    rewriting.value = false;
  }
};
const undoRewrite = () => {
  welcome.value = beforeRewrite.value;
  beforeRewrite.value = '';
  keepWelcome();
};

const phone = computed(() => normalizePhone(props.driverPhone));
const money = computed(() => parseMoney(value.value));
const installed = computed(() => Boolean(version.value));
const people = computed(() => [
  ...TEAM.map(person => ({
    key: person.label,
    name: person.label,
    phone: person.phone,
    role:
      creator.value === person.label
        ? t('ROTTA_HUB.GROUP.ROLE_CREATOR')
        : t('ROTTA_HUB.GROUP.ROLE_TEAM'),
  })),
  {
    key: 'driver',
    name: props.driverName || t('ROTTA_HUB.GROUP.DRIVER'),
    phone: phone.value,
    missing: !phone.value,
    role: phone.value
      ? t('ROTTA_HUB.GROUP.DRIVER')
      : t('ROTTA_HUB.GROUP.NO_PHONE'),
  },
]);
const formatFirst = fullName => {
  const [first = ''] = fullName.trim().split(/\s+/);
  return first.charAt(0).toUpperCase() + first.slice(1).toLowerCase();
};
const initials = fullName =>
  fullName
    .split(/\s+/)
    .slice(0, 2)
    .map(word => word[0])
    .join('')
    .toUpperCase();
const membersLine = computed(() =>
  [
    t('ROTTA_HUB.GROUP.YOU'),
    partnerOf(creator.value),
    formatFirst(props.driverName) || t('ROTTA_HUB.GROUP.DRIVER'),
  ].join(', ')
);

const job = computed(() =>
  groupJob({
    name: name.value,
    driverPhone: props.driverPhone,
    driverName: props.driverName,
    welcome: welcome.value,
  })
);
const blocker = computed(() => {
  if (!creator.value) return t('ROTTA_HUB.GROUP.NEED_CREATOR');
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

// Four stages on the bar; the text under it says the exact step.
const STAGES = [
  ['sent', 'opening', 'waiting_whatsapp', 'login_required'],
  ['checking'],
  ['creating'],
  ['welcome'],
];
const stageIndex = computed(() =>
  run.value?.status === 'done'
    ? STAGES.length
    : STAGES.findIndex(stage => stage.includes(run.value?.status))
);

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
  editing.value = false;
  beforeRewrite.value = '';
  rewriteError.value = '';
  welcomeTemplate.value = '';
  saveWelcome('');
  welcome.value = suggestedWelcome.value;
};

onBeforeUnmount(() => {
  alive = false;
  if (welcomeSaveTimer) {
    clearTimeout(welcomeSaveTimer);
    if (welcomeEdited.value) saveWelcome(welcomeTemplate.value);
  }
  clearTimeout(silenceTimer);
  clearTimeout(copiedTimer);
});
</script>

<template>
  <section class="rotta-group">
    <button
      type="button"
      class="rotta-group__head"
      :aria-expanded="open"
      @click="open = !open"
    >
      <span class="rotta-group__app" aria-hidden="true">
        <span class="i-ph-whatsapp-logo-fill size-5" />
      </span>
      <span class="min-w-0 flex-1">
        <span class="rotta-group__title">{{ t('ROTTA_HUB.GROUP.TITLE') }}</span>
        <span class="rotta-group__sub">{{
          t('ROTTA_HUB.GROUP.SUBTITLE')
        }}</span>
      </span>
      <span class="rotta-group__ext" :class="{ 'is-on': installed }">
        <span class="rotta-group__led" aria-hidden="true" />
        {{
          installed ? t('ROTTA_HUB.GROUP.EXT_ON') : t('ROTTA_HUB.GROUP.EXT_OFF')
        }}
      </span>
      <span
        class="i-lucide-chevron-down size-4 shrink-0 text-n-slate-10 transition-transform motion-reduce:transition-none"
        :class="{ 'rotate-180': open }"
        aria-hidden="true"
      />
    </button>

    <div v-if="open" class="rotta-group__body">
      <div v-if="!installed" class="rotta-group__install">
        <p>{{ t('ROTTA_HUB.GROUP.EXT_HINT') }}</p>
        <div class="flex flex-wrap gap-2">
          <a
            :href="extensionZip"
            download="rotta-controller-whatsapp.zip"
            class="rg-btn is-brand no-underline"
          >
            <span class="i-lucide-download size-4" aria-hidden="true" />
            {{ t('ROTTA_HUB.GROUP.DOWNLOAD') }}
          </a>
          <button type="button" class="rg-btn" @click="guideRef?.open()">
            {{ t('ROTTA_HUB.GROUP.HOW') }}
          </button>
        </div>
      </div>

      <div class="rotta-group__columns">
        <div class="flex min-w-0 flex-col gap-3">
          <div class="rotta-group__who">
            <span id="rg-who">{{ t('ROTTA_HUB.GROUP.CREATOR') }}</span>
            <span v-if="loginCreator" class="rg-me">
              <span
                class="rg-avatar"
                :class="`is-${loginCreator.toLowerCase()}`"
                aria-hidden="true"
              >
                {{ initials(loginCreator) }}
              </span>
              <strong>{{ loginCreator }}</strong>
              <small>{{ t('ROTTA_HUB.GROUP.CREATOR_LOGIN') }}</small>
            </span>
            <div
              v-else
              class="rg-segments"
              role="radiogroup"
              aria-labelledby="rg-who"
            >
              <button
                v-for="person in TEAM"
                :key="person.label"
                type="button"
                role="radio"
                :aria-checked="creator === person.label"
                :class="{ 'is-on': creator === person.label }"
                @click="chosenCreator = person.label"
              >
                {{ person.label }}
              </button>
            </div>
          </div>

          <div class="rg-list">
            <label class="rg-field">
              <span class="rg-field__label">
                {{ t('ROTTA_HUB.GROUP.NAME') }}
                <button
                  v-if="nameEdited"
                  type="button"
                  class="rg-link"
                  @click.prevent="resetName"
                >
                  {{ t('ROTTA_HUB.GROUP.RESET') }}
                </button>
              </span>
              <input
                v-model="name"
                type="text"
                maxlength="100"
                class="rg-input"
                @input="nameEdited = true"
              />
            </label>
            <label class="rg-field">
              <span class="rg-field__label">
                {{ t('ROTTA_HUB.GROUP.VALUE') }}
              </span>
              <input
                v-model="value"
                type="text"
                inputmode="decimal"
                class="rg-input is-money"
                :placeholder="t('ROTTA_HUB.GROUP.VALUE_PLACEHOLDER')"
                :aria-invalid="!money"
                @focus="valueFocused = true"
                @blur="onValueBlur"
              />
              <span
                v-if="valueSaved"
                class="rg-hint"
                :class="{ 'is-bad': valueSaved === 'error' }"
                role="status"
              >
                {{ VALUE_TEXT[valueSaved] }}
              </span>
            </label>
          </div>

          <div class="flex min-w-0 flex-col gap-1.5">
            <span class="rg-caption">{{ t('ROTTA_HUB.GROUP.PEOPLE') }}</span>
            <ul class="rg-list">
              <li v-for="person in people" :key="person.key" class="rg-person">
                <span
                  class="rg-avatar"
                  :class="`is-${person.key.toLowerCase()}`"
                  aria-hidden="true"
                >
                  <span
                    v-if="person.key === 'driver'"
                    class="i-lucide-truck size-4"
                  />
                  <template v-else>{{ initials(person.name) }}</template>
                </span>
                <span class="min-w-0 flex-1">
                  <span class="rg-person__name">{{ person.name }}</span>
                  <span v-if="person.phone" class="rg-person__phone">
                    {{ formatPhone(person.phone) }}
                  </span>
                </span>
                <span class="rg-role" :class="{ 'is-bad': person.missing }">
                  {{ person.role }}
                </span>
              </li>
            </ul>
            <p class="rg-hint">{{ t('ROTTA_HUB.GROUP.PEOPLE_NOTE') }}</p>
          </div>
        </div>

        <!-- The group as it will look on WhatsApp -->
        <div class="rg-chat">
          <div class="rg-chat__top">
            <span class="rg-chat__photo" aria-hidden="true">
              <span class="i-ph-users-three-fill size-5" />
            </span>
            <span class="min-w-0">
              <strong>{{ name || t('ROTTA_HUB.GROUP.NAME') }}</strong>
              <small>{{ membersLine }}</small>
            </span>
          </div>
          <div class="rg-chat__wall">
            <span class="rg-chat__day">{{ t('ROTTA_HUB.GROUP.WELCOME') }}</span>
            <div
              class="rg-bubble"
              :class="{ 'is-editing': editing, 'is-busy': rewriting }"
            >
              <textarea
                v-if="editing"
                ref="editor"
                v-model="welcome"
                rows="14"
                maxlength="4000"
                :aria-label="t('ROTTA_HUB.GROUP.WELCOME')"
                @input="keepWelcome"
              />
              <button
                v-else
                type="button"
                class="rg-bubble__text"
                :title="t('ROTTA_HUB.GROUP.EDIT')"
                :disabled="rewriting"
                @click="editWelcome"
              >
                <WelcomeText />
              </button>
              <span v-if="!editing" class="rg-bubble__time" aria-hidden="true">
                <span class="i-lucide-check-check size-3.5" />
              </span>
            </div>
          </div>
          <div class="rg-chat__tools">
            <button
              type="button"
              class="rg-btn is-ai"
              :disabled="rewriting || !welcome.trim()"
              @click="rewriteWelcome"
            >
              <span
                class="size-4"
                :class="
                  rewriting
                    ? 'i-lucide-loader-circle motion-safe:animate-spin'
                    : 'i-lucide-sparkles'
                "
                aria-hidden="true"
              />
              {{
                rewriting
                  ? t('ROTTA_HUB.GROUP.REWRITING')
                  : t('ROTTA_HUB.GROUP.REWRITE')
              }}
            </button>
            <button
              v-if="beforeRewrite && !rewriting"
              type="button"
              class="rg-btn"
              @click="undoRewrite"
            >
              {{ t('ROTTA_HUB.GROUP.UNDO') }}
            </button>
            <button
              type="button"
              class="rg-btn"
              :disabled="rewriting"
              @click="editing ? (editing = false) : editWelcome()"
            >
              {{
                editing
                  ? t('ROTTA_HUB.GROUP.EDIT_DONE')
                  : t('ROTTA_HUB.GROUP.EDIT')
              }}
            </button>
            <button
              v-if="welcomeEdited && !rewriting"
              type="button"
              class="rg-link ms-auto"
              @click="resetWelcome"
            >
              {{ t('ROTTA_HUB.GROUP.RESET') }}
            </button>
          </div>
          <p
            class="rg-hint px-3 pb-3"
            :class="{ 'is-bad': rewriteError }"
            role="status"
          >
            {{
              rewriteError ||
              (welcomeEdited
                ? t('ROTTA_HUB.GROUP.WELCOME_SAVED')
                : t('ROTTA_HUB.GROUP.WELCOME_HINT'))
            }}
          </p>
        </div>
      </div>

      <div
        v-if="run?.status === 'done'"
        role="status"
        class="rotta-group__done"
      >
        <span
          class="i-lucide-circle-check size-5 shrink-0"
          aria-hidden="true"
        />
        <div class="min-w-0 flex-1">
          <p class="font-semibold">
            {{ t('ROTTA_HUB.GROUP.DONE', { name: run.name || name }) }}
          </p>
          <p v-if="run.invited?.length">
            {{
              t('ROTTA_HUB.GROUP.INVITED', { names: run.invited.join(', ') })
            }}
          </p>
          <p v-if="run.missing?.length" class="is-bad">
            {{
              t('ROTTA_HUB.GROUP.MISSING', { names: run.missing.join(', ') })
            }}
          </p>
          <p v-if="welcome && run.welcomeSent === false" class="is-bad">
            {{ t('ROTTA_HUB.GROUP.WELCOME_FAILED') }}
          </p>
          <button
            v-if="run.link"
            type="button"
            class="rg-btn mt-2"
            @click="copy(run.link, 'invite')"
          >
            <span class="i-lucide-copy size-4" aria-hidden="true" />
            {{
              copied === 'invite'
                ? t('ROTTA_HUB.GROUP.COPIED')
                : t('ROTTA_HUB.GROUP.COPY_INVITE')
            }}
          </button>
        </div>
      </div>
      <div v-else-if="stepText" class="flex flex-col gap-2">
        <div v-if="busy" class="rg-steps" aria-hidden="true">
          <span
            v-for="(stage, index) in STAGES"
            :key="stage[0]"
            :class="{
              'is-done': index < stageIndex,
              'is-now': index === stageIndex,
            }"
          />
        </div>
        <p
          role="status"
          class="rg-status"
          :class="{ 'is-bad': run?.status === 'error' }"
        >
          {{ stepText }}
        </p>
      </div>
      <p v-else-if="blocker" class="rg-status is-warn" role="status">
        {{ blocker }}
      </p>

      <div class="rotta-group__actions">
        <button
          type="button"
          class="rg-btn is-large"
          :title="t('ROTTA_HUB.GROUP.COPY_LINK_HINT')"
          :disabled="Boolean(blocker)"
          @click="copyLink"
        >
          <span class="i-lucide-link size-4" aria-hidden="true" />
          {{
            copied === 'link'
              ? t('ROTTA_HUB.GROUP.COPIED')
              : t('ROTTA_HUB.GROUP.COPY_LINK')
          }}
        </button>
        <button
          type="button"
          class="rg-btn is-large is-whatsapp"
          :disabled="Boolean(blocker) || !installed || busy || rewriting"
          :title="installed ? '' : t('ROTTA_HUB.GROUP.EXT_OFF')"
          @click="create"
        >
          <span
            class="size-5"
            :class="
              busy
                ? 'i-lucide-loader-circle motion-safe:animate-spin'
                : 'i-ph-whatsapp-logo-fill'
            "
            aria-hidden="true"
          />
          {{ t('ROTTA_HUB.GROUP.CREATE') }}
        </button>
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
.rotta-group {
  --rg-green: #2f8f57;
  --rg-fill: rgb(120 100 80 / 0.09);
  --rg-line: rgb(60 45 30 / 0.1);
  --rg-wall: var(--rotta-wall, #ece3d5);
  --rg-bubble: var(--rotta-wall-out, #dbe8c9);
  --rg-bubble-ink: var(--rotta-ink, #22301b);

  container-type: inline-size;
  min-width: 0;
  @apply bg-n-solid-1;
  border-radius: 1rem;
  box-shadow:
    0 0 0 0.5px rgb(60 45 30 / 0.16),
    0 1px 3px rgb(60 45 30 / 0.07);
}

:global(.dark .rotta-group) {
  --rg-green: #3f9e68;
  --rg-fill: rgb(235 220 200 / 0.09);
  --rg-line: rgb(235 220 200 / 0.12);
  --rg-wall: var(--rotta-wall, #15130f);
  --rg-bubble: var(--rotta-wall-out, #33462b);
  --rg-bubble-ink: var(--rotta-ink, #eef4e6);

  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.08);
}

.rotta-group__head {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  min-width: 0;
  padding: 0.875rem 1rem;
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: inherit;
}

.rotta-group__app {
  display: grid;
  flex: 0 0 auto;
  width: 2.5rem;
  height: 2.5rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #53c274, #2f9a55);
  border-radius: 0.7rem;
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.35),
    0 2px 5px rgb(30 100 55 / 0.25);
}

.rotta-group__title,
.rotta-group__sub {
  display: block;
}

.rotta-group__title {
  font-size: 0.9375rem;
  font-weight: 650;
  letter-spacing: -0.01em;
  @apply text-n-slate-12;
}

.rotta-group__sub {
  font-size: 0.75rem;
  @apply text-n-slate-11;
}

.rotta-group__ext {
  display: inline-flex;
  flex: 0 0 auto;
  gap: 0.375rem;
  align-items: center;
  font-size: 0.75rem;
  font-weight: 500;
  @apply text-n-slate-11;
}

.rotta-group__led {
  width: 0.5rem;
  height: 0.5rem;
  background: #c98b22;
  border-radius: 50%;
}

.rotta-group__ext.is-on .rotta-group__led {
  background: var(--rg-green);
}

.rotta-group__body {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  padding: 0.125rem 1rem 1rem;
}

.rotta-group__install {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  background: rgb(201 139 34 / 0.13);
  border-radius: 0.75rem;
}

.rotta-group__install p {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  @apply text-n-slate-12;
}

.rotta-group__columns {
  display: grid;
  gap: 1rem;
}

.rotta-group__who {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
  font-size: 0.8125rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.rg-me {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  min-height: 2.125rem;
}

.rg-me .rg-avatar {
  width: 1.5rem;
  height: 1.5rem;
  font-size: 0.6875rem;
}

.rg-me small {
  font-size: 0.75rem;
  font-weight: 400;
  @apply text-n-slate-11;
}

.rg-segments {
  display: grid;
  grid-auto-columns: 1fr;
  grid-auto-flow: column;
  padding: 0.125rem;
  background: var(--rg-fill);
  border-radius: 0.6rem;
}

.rg-segments button {
  min-height: 1.875rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 500;
  @apply text-n-slate-11;
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
  transition: background-color 160ms ease;
}

.rg-segments button.is-on {
  font-weight: 650;
  @apply bg-n-solid-1 text-n-slate-12;
  box-shadow:
    0 0 0 0.5px var(--rg-line),
    0 1px 3px rgb(60 45 30 / 0.16);
}

.rg-list {
  padding: 0;
  margin: 0;
  overflow: hidden;
  list-style: none;
  background: var(--rg-fill);
  border-radius: 0.8rem;
}

.rg-list > * + * {
  border-top: 1px solid var(--rg-line);
}

.rg-field {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  padding: 0.5rem 0.75rem;
}

.rg-field:focus-within {
  background: rgb(var(--rotta-accent-rgb, 186 107 66) / 0.08);
}

.rg-field__label {
  display: flex;
  justify-content: space-between;
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.3;
  @apply text-n-slate-11;
}

.rg-field .rg-input {
  width: 100%;
  height: 1.625rem;
  min-height: 0;
  padding: 0 !important;
  margin: 0 !important;
  font-size: 0.875rem !important;
  font-weight: 500;
  @apply text-n-slate-12;
  background: transparent !important;
  border: 0 !important;
  outline: none !important;
  box-shadow: none !important;
}

.rg-field .rg-input.is-money {
  font-size: 1.0625rem !important;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
}

.rg-caption,
.rg-hint {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
  @apply text-n-slate-11;
}

.rg-link {
  padding: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--rotta-accent-ink, #a45730);
  background: transparent;
  border: 0;
}

.rg-link:hover {
  text-decoration: underline;
}

.rg-person {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 3rem;
  padding: 0.4375rem 0.75rem;
}

.rg-avatar {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  font-size: 0.8125rem;
  font-weight: 650;
  color: #fff;
  background: linear-gradient(180deg, #9a8b78, #7b6d5c);
  border-radius: 50%;
}

.rg-avatar.is-kelvin {
  background: linear-gradient(180deg, #6f8a5c, #566f45);
}

.rg-avatar.is-caio {
  background: linear-gradient(180deg, #5d7c96, #456279);
}

.rg-avatar.is-driver {
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #c57a50),
    var(--rotta-accent-bottom, #a45730)
  );
}

.rg-person__name,
.rg-person__phone {
  display: block;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rg-person__name {
  font-size: 0.8125rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.rg-person__phone {
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-11;
}

.rg-role {
  flex: 0 0 auto;
  font-size: 0.75rem;
  @apply text-n-slate-11;
}

.rg-chat {
  display: flex;
  flex-direction: column;
  min-width: 0;
  overflow: hidden;
  background: var(--rg-fill);
  border-radius: 0.95rem;
  box-shadow: inset 0 0 0 0.5px var(--rg-line);
}

.rg-chat__top {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  padding: 0.625rem 0.75rem;
}

.rg-chat__photo {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #a59786, #857767);
  border-radius: 50%;
}

.rg-chat__top strong,
.rg-chat__top small {
  display: block;
  overflow: hidden;
  text-overflow: ellipsis;
}

.rg-chat__top strong {
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  font-size: 0.8125rem;
  font-weight: 650;
  line-height: 1.3;
  @apply text-n-slate-12;
}

.rg-chat__top small {
  font-size: 0.75rem;
  white-space: nowrap;
  @apply text-n-slate-11;
}

.rg-chat__wall {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 0.625rem;
  align-items: flex-end;
  padding: 0.75rem;
  background: var(--rg-wall);
}

.rg-chat__day {
  align-self: center;
  padding: 0.1875rem 0.625rem;
  font-size: 0.6875rem;
  font-weight: 500;
  @apply bg-n-solid-1 text-n-slate-11;
  border-radius: 0.5rem;
}

.rg-bubble {
  position: relative;
  width: min(100%, 25rem);
  color: var(--rg-bubble-ink);
  background: var(--rg-bubble);
  border-radius: 0.875rem 0.25rem 0.875rem 0.875rem;
  box-shadow: 0 1px 1px rgb(60 45 30 / 0.14);
}

.rg-bubble.is-editing {
  width: 100%;
  box-shadow: 0 0 0 2px var(--rotta-accent, #ba6b42);
}

.rg-bubble.is-busy .rg-bubble__text {
  opacity: 0.45;
}

.rg-bubble__text,
.rg-bubble textarea {
  display: block;
  width: 100%;
  padding: 0.5625rem 0.75rem 1.375rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 400;
  line-height: 1.45;
  color: inherit;
  text-align: start;
  overflow-wrap: anywhere;
  white-space: pre-wrap;
  cursor: text;
  background: transparent;
  border: 0;
  border-radius: inherit;
  outline: none;
  box-shadow: none;
  transition: opacity 160ms ease;
}

.rg-bubble__text :deep(strong) {
  font-weight: 700;
}

.rg-bubble textarea {
  min-height: 12rem;
  padding-bottom: 0.5625rem;
  resize: vertical;
  field-sizing: content;
}

.rg-bubble__time {
  position: absolute;
  inset-inline-end: 0.625rem;
  bottom: 0.3125rem;
  color: #4f86a8;
}

.rg-chat__tools {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  padding: 0.625rem 0.75rem 0.5rem;
}

.rg-btn {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  justify-content: center;
  min-height: 2.125rem;
  padding: 0.25rem 0.8rem;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.2;
  @apply text-n-slate-12;
  background: rgb(var(--slate-12) / 0.07);
  border: 0;
  border-radius: 999px;
  transition:
    filter 150ms ease,
    transform 120ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rg-btn.is-brand {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
}

.rg-btn.is-ai {
  color: var(--rotta-accent-ink, #8a4522);
  background: rgb(var(--rotta-accent-rgb, 186 107 66) / 0.16);
}

.rg-btn.is-large {
  min-height: 2.75rem;
  padding-inline: 1.125rem;
  font-size: 0.875rem;
  border-radius: 0.85rem;
}

.rg-btn.is-whatsapp {
  flex: 1 1 auto;
  color: #fff;
  background: linear-gradient(180deg, #3fa566, #2b844d);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.25),
    0 1px 3px rgb(25 85 48 / 0.3);
}

.rg-btn:active:not(:disabled) {
  transform: scale(0.98);
}

.rg-btn:disabled {
  cursor: not-allowed;
  opacity: 0.5;
}

@media (hover: hover) and (pointer: fine) {
  .rg-btn:hover:not(:disabled) {
    filter: brightness(0.95);
  }
}

.rotta-group :is(button, a):focus-visible {
  outline: 2px solid var(--rotta-accent, #ba6b42);
  outline-offset: 2px;
}

.rotta-group__done {
  display: flex;
  gap: 0.625rem;
  padding: 0.875rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  @apply text-n-slate-12;
  background: rgb(59 147 103 / 0.14);
  border-radius: 0.85rem;
}

.rotta-group__done > span:first-child {
  color: var(--rg-green);
}

.rotta-group__done p {
  margin: 0;
}

.rg-steps {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 0.25rem;
}

.rg-steps span {
  height: 0.3125rem;
  background: var(--rg-fill);
  border-radius: 999px;
}

.rg-steps .is-done {
  background: var(--rg-green);
}

.rg-steps .is-now {
  background: rgb(59 147 103 / 0.45);
}

.rg-status {
  margin: 0;
  font-size: 0.8125rem;
  text-align: center;
  @apply text-n-slate-12;
}

.rg-status.is-warn {
  color: #82560f;
}

.is-bad {
  color: #a5443b !important;
}

.rotta-group__actions {
  display: flex;
  flex-wrap: wrap-reverse;
  gap: 0.5rem;
}

@container (min-width: 38rem) {
  .rotta-group__columns {
    grid-template-columns: minmax(0, 0.85fr) minmax(0, 1fr);
  }
}

@container (max-width: 24rem) {
  .rotta-group__ext {
    display: none;
  }

  .rg-btn.is-large {
    flex: 1 1 100%;
  }
}

:global(.dark .rotta-group .is-bad) {
  color: #eea59d !important;
}

:global(.dark .rotta-group .rg-link),
:global(.dark .rotta-group .rg-btn.is-ai) {
  color: var(--rotta-accent-ink, #eab998);
}

:global(.dark .rotta-group .rg-status.is-warn) {
  color: #efc67d;
}

@media (prefers-reduced-motion: reduce) {
  .rg-btn,
  .rg-bubble__text {
    transition: none;
  }
}
</style>

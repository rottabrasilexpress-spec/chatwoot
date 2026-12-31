<script setup>
import { computed, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useStore } from 'vuex';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CrewNotice from './CrewNotice.vue';
import FinishNotice from './FinishNotice.vue';
import FinishPopup from './FinishPopup.vue';
import SignatureNotice from './SignatureNotice.vue';
import MessageAPI from 'dashboard/api/inbox/message';
import api from 'dashboard/api/rottaCalendar';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { runPaymentJob } from 'dashboard/composables/usePaymentActions';
import { useFinishPopup } from 'dashboard/composables/useFinishPopup';
import { useRottaToday } from 'dashboard/composables/useRottaToday';
import {
  crewKey,
  signKey,
  useRottaCalendarAlerts,
} from 'dashboard/composables/useRottaCalendarAlerts';
import { calendarError } from 'dashboard/composables/useRottaCalendar';
import {
  dateNotices,
  dismissDateNotice,
} from 'dashboard/composables/useRottaDateNotices';
import {
  KINDS,
  dateRange,
  evidence,
  plural,
} from 'dashboard/helper/rottaCalendar';
import { draftInConversation } from 'dashboard/helper/conversationDraft';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { signingPause, signingText } from 'dashboard/helper/rottaFinish';
import { frontendURL } from 'dashboard/helper/URLHelper';
import '../RottaPayments/tokens.css';
import './calendar.css';
import './notices.css';

// What the team is asked on any screen of the chat: the moves ready to be
// finished, the signatures still missing and the people to hire. A date the AI
// has just moved comes on top. One subject is open at a time.
const DONE_MS = 7000;
// Long enough to read what was sent and open the conversation.
const SENT_MS = 15000;
// The message written by hand goes out some seconds after it is in the field.
const WRITTEN_MS = 60000;

const route = useRoute();
const router = useRouter();
const store = useStore();
const { accountId } = useAccount();
const today = useRottaToday();
const {
  rows,
  loaded,
  finish,
  signatures,
  hire,
  later,
  forget,
  finishMove,
  forgetMove,
  quiet,
  refresh,
  keepSignature,
  forgetSignature,
  stopSignature,
} = useRottaCalendarAlerts(accountId);
const { row: justPaid, close: closePopup } = useFinishPopup(
  finish,
  today,
  loaded
);

const busy = reactive({});
const done = reactive({});
const timers = {};
const keyOf = crewKey;
// The calendar already shows this list beside the days.
const asks = computed(
  () => rows.value.length > 0 && route.name !== 'rotta_calendar'
);

// On a phone they start closed and piled up: the screen is for the chat.
const isPhone = window.innerWidth < 640;
const piled = ref(isPhone);
const chosen = ref(isPhone ? 'none' : '');
const sections = computed(() =>
  [
    finish.value.length && 'finish',
    signatures.value.length && 'signatures',
    asks.value && 'crew',
  ].filter(Boolean)
);
const current = computed(() => {
  if (chosen.value === 'none') return '';
  return sections.value.includes(chosen.value)
    ? chosen.value
    : sections.value[0];
});
// Closed, they are one small capsule at the bottom of the list. Over the top
// of the screen they covered the search and the buttons of the conversation.
const isPiled = computed(() => piled.value && sections.value.length > 0);
const inConversation = computed(() => Boolean(route.params.conversation_id));
const unfold = () => {
  piled.value = false;
  chosen.value = sections.value.length === 1 ? sections.value[0] : 'none';
};
const fold = () => {
  piled.value = true;
  chosen.value = 'none';
};
const toggle = key => {
  chosen.value = current.value === key ? 'none' : key;
};
watch(inConversation, opened => {
  if (isPhone && opened) fold();
});
// What somebody is about to click does not move because of something new.
const inside = ref(false);
watch(sections, (_, before) => {
  const [first] = before || [];
  if (inside.value && !chosen.value && first) chosen.value = first;
});

const run = async (key, task) => {
  if (busy[key]) return false;
  busy[key] = true;
  try {
    await task();
    return true;
  } catch (error) {
    useAlert(calendarError(error));
    return false;
  } finally {
    delete busy[key];
  }
};
const confirmOne = async row => {
  const key = keyOf(row);
  if (!(await run(key, () => hire(row)))) return false;
  done[key] = true;
  timers[key] = window.setTimeout(() => {
    forget(row);
    delete done[key];
  }, DONE_MS);
  return true;
};
// One after the other: they are all kept in the same record of the client.
const confirm = async list => {
  const key = `crew-${list[0].id}`;
  if (busy[key]) return;
  busy[key] = true;
  try {
    await list.reduce(
      async (before, row) => (await before) && confirmOne(row),
      Promise.resolve(true)
    );
  } finally {
    delete busy[key];
  }
};
const takeBack = async row => {
  const key = keyOf(row);
  window.clearTimeout(timers[key]);
  if (await run(key, () => hire(row, false))) delete done[key];
};
const notYet = list => {
  const clients = new Set(list.map(({ id }) => id)).size;
  return run(clients > 1 ? 'all' : `crew-${list[0].id}`, () => later(list));
};

const finishRow = async row => {
  const key = `finish-${row.id}`;
  if (!(await run(key, () => finishMove(row)))) return;
  done[row.id] = true;
  timers[key] = window.setTimeout(() => {
    delete done[row.id];
    forgetMove(row);
  }, DONE_MS);
};
const reopen = async row => {
  const key = `finish-${row.id}`;
  window.clearTimeout(timers[key]);
  if (!(await run(key, () => finishMove(row, false)))) return;
  delete done[row.id];
  useAlert('Pronto, voltou para Clientes fechados.');
};
const openChat = ({ id }) =>
  router.push(frontendURL(`accounts/${accountId.value}/conversations/${id}`));
const finishLater = row => run(`finish-${row.id}`, () => quiet('finish', row));
const popupChat = row => {
  closePopup();
  openChat(row);
};

const write = async (row, text) => {
  const key = `write-${signKey(row)}`;
  await run(key, async () => {
    const target = { conversationId: row.id, text };
    if (!(await draftInConversation({ store, router }, target))) return;
    // Out of the way of the message field. The notice only goes away when the
    // message is really sent.
    if (isPhone) fold();
    else chosen.value = 'none';
    window.setTimeout(refresh, WRITTEN_MS);
  });
};

// One click: the ClickSign link and the message on WhatsApp, together. With
// the link out and the message not, only the message is tried again.
const progress = reactive({});
const checks = reactive({});
const checkResend = async row => {
  const key = signKey(row);
  if (key in checks) return;
  checks[key] = null;
  try {
    const { data } = await RottaHubAPI.checkResend(
      row.contact_id,
      row.envelope_id
    );
    checks[key] = data;
  } catch (error) {
    checks[key] = { error: calendarError(error) };
  }
};
const sendLink = async row => {
  if (row.level !== 'expired') {
    await RottaHubAPI.remind(row.contact_id, row.envelope_id);
    return null;
  }
  return runPaymentJob(() =>
    RottaHubAPI.resendDocument(row.contact_id, row.envelope_id)
  );
};
const charge = async row => {
  const key = signKey(row);
  const before = progress[key];
  if (before && before.step !== 'half') return;
  let sent = before?.sent || null;
  if (!before) {
    progress[key] = { step: 'link' };
    try {
      sent = await sendLink(row);
    } catch (error) {
      delete progress[key];
      useAlert(calendarError(error));
      return;
    }
    keepSignature(row);
  }
  progress[key] = { step: 'message', sent };
  try {
    await MessageAPI.create({
      conversationId: row.id,
      message: signingText(row, { withLink: true, sent }),
      private: false,
    });
  } catch (error) {
    progress[key] = { step: 'half', sent };
    return;
  }
  progress[key] = { step: 'done', sent };
  timers[key] = window.setTimeout(() => {
    forgetSignature(row);
    delete progress[key];
    delete checks[key];
  }, SENT_MS);
};
const signLater = row =>
  run(`later-${signKey(row)}`, async () => {
    await quiet('signatures', row);
    useAlert(`Combinado. Este aviso volta ${signingPause(row.level)}.`);
  });
// For the whole team, until the document is sent again.
const stopped = reactive({});
const stopAsking = async row => {
  const key = signKey(row);
  if (!(await run(`stop-${key}`, () => stopSignature(row)))) return;
  stopped[key] = true;
  timers[`stop-${key}`] = window.setTimeout(() => {
    forgetSignature(row);
    delete stopped[key];
  }, DONE_MS);
};
const askAgain = async row => {
  const key = signKey(row);
  window.clearTimeout(timers[`stop-${key}`]);
  if (await run(`stop-${key}`, () => stopSignature(row, false)))
    delete stopped[key];
};
const openDocument = row =>
  openHubDoc({
    contactId: row.contact_id,
    conversationId: row.id,
    freightId: row.freight_id,
    docKey: row.doc,
    closed: true,
  });

const goTo = id =>
  router.push({
    name: 'rotta_calendar',
    params: { accountId: accountId.value },
    query: id ? { cliente: id } : {},
  });

const see = notice => {
  dismissDateNotice(notice.key);
  goTo(notice.id);
};
const undo = async notice => {
  const ids = notice.changes.map(({ id }) => id);
  if (await run(notice.key, () => api.undo(notice.id, ids))) {
    dismissDateNotice(notice.key);
    useAlert('Pronto, a data voltou a ser a de antes.');
  }
};
const sentence = change => {
  const name = KINDS[change.kind].name;
  const day = dateRange(change.to, change.to_end, today.value);
  return change.done ? `${name} feita em ${day}` : `${name} agora em ${day}`;
};
const before = change => {
  if (!change.from) return 'Antes estava sem data';
  const day = dateRange(change.from, change.from_end, today.value);
  return change.done ? `No calendário estava ${day}` : `Antes era ${day}`;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <TransitionGroup
    tag="div"
    class="rotta-fin rotta-cal cal-notices"
    :class="{ 'is-piled': isPiled }"
    name="cal-notice"
    @pointerenter="inside = true"
    @pointerleave="inside = false"
  >
    <section
      v-for="notice in dateNotices"
      :key="notice.key"
      class="cal-notice"
      role="status"
    >
      <div class="cal-notice__top">
        <Avatar
          :name="notice.name"
          :src="notice.photo"
          :size="40"
          rounded-full
        />
        <div class="cal-notice__text">
          <b>{{ notice.name }}</b>
          <p
            v-for="change in notice.changes"
            :key="change.id"
            :class="`is-${change.kind}`"
          >
            <span>{{ sentence(change) }}</span>
            <small>{{ before(change) }}</small>
          </p>
        </div>
        <button
          type="button"
          class="cal-notice__close"
          aria-label="Fechar aviso"
          @click="dismissDateNotice(notice.key)"
        >
          <Icon icon="i-lucide-x" />
        </button>
      </div>
      <p v-if="notice.changes[0].quote" class="cal-notice__quote">
        <Icon icon="i-lucide-sparkles" />
        <span>
          {{ evidence(notice.changes[0]) }}:
          <q>{{ notice.changes[0].quote }}</q>
        </span>
      </p>
      <div class="cal-notice__buttons">
        <button
          type="button"
          class="fin-btn"
          :disabled="busy[notice.key]"
          @click="undo(notice)"
        >
          {{ busy[notice.key] ? 'Voltando…' : 'Desfazer' }}
        </button>
        <button type="button" class="fin-btn is-main" @click="see(notice)">
          Ver no calendário
        </button>
      </div>
    </section>

    <FinishNotice
      v-if="finish.length && !justPaid && !isPiled"
      key="finish"
      :rows="finish"
      :done="done"
      :busy="busy"
      :today="today"
      :open="current === 'finish'"
      @toggle="toggle('finish')"
      @finish="finishRow"
      @undo="reopen"
      @later="finishLater"
      @chat="openChat"
    />

    <SignatureNotice
      v-if="signatures.length && !isPiled"
      key="signatures"
      :rows="signatures"
      :busy="busy"
      :progress="progress"
      :checks="checks"
      :stopped="stopped"
      :today="today"
      :open="current === 'signatures'"
      @toggle="toggle('signatures')"
      @charge="charge"
      @check="checkResend"
      @write="write"
      @document="openDocument"
      @chat="openChat"
      @later="signLater"
      @stop="stopAsking"
      @resume="askAgain"
    />

    <CrewNotice
      v-if="asks && !isPiled"
      key="helpers"
      :rows="rows"
      :done="done"
      :busy="busy"
      :today="today"
      :open="current === 'crew'"
      @toggle="toggle('crew')"
      @hire="confirm"
      @undo="takeBack"
      @later="notYet"
      @see="goTo"
    />

    <button
      v-if="isPiled && !inConversation"
      key="pile"
      type="button"
      class="cal-notices__more is-pile"
      @click="unfold"
    >
      <Icon icon="i-lucide-bell" />
      {{ plural(sections.length, 'aviso', 'avisos') }}
    </button>
    <button
      v-else-if="isPhone && sections.length && !isPiled"
      key="fold"
      type="button"
      class="cal-notices__more"
      @click="fold"
    >
      Fechar avisos
    </button>
  </TransitionGroup>
  <Teleport to="body">
    <FinishPopup
      v-if="justPaid"
      :key="justPaid.id"
      :row="justPaid"
      :today="today"
      :done="Boolean(done[justPaid.id])"
      :busy="Boolean(busy[`finish-${justPaid.id}`])"
      @finish="finishRow(justPaid)"
      @undo="reopen(justPaid)"
      @later="finishLater(justPaid)"
      @chat="popupChat(justPaid)"
      @close="closePopup"
    />
  </Teleport>
</template>

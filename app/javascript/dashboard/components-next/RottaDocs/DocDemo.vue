<script setup>
import { computed, reactive, ref } from 'vue';
import DocCheckStep from './DocCheckStep.vue';
import DocPeopleCheck from './DocPeopleCheck.vue';
import DocSendStep from './DocSendStep.vue';
import DocSteps from './DocSteps.vue';
import DocTrackStep from './DocTrackStep.vue';
import { formValues } from './docFields';

// The real steps of the document window with an invented client, for the
// guide of what is new. Nothing here talks to the server.
const props = defineProps({
  step: { type: String, required: true },
  sample: { type: Object, required: true },
});

const CONTRACT = { type: 'contract' };
const INVENTORY = { type: 'inventory' };
const SENT = {
  ...CONTRACT,
  contact: props.sample.contact,
  move: props.sample.move,
  conversationId: 1,
  isConversationOpen: true,
};
const STEP = {
  check: { view: DocCheckStep, position: 0, props: CONTRACT },
  driver: { view: DocCheckStep, position: 0, props: INVENTORY },
  who: { view: DocPeopleCheck, position: 1, props: CONTRACT },
  send: { view: DocSendStep, position: 2 },
  track: { view: DocTrackStep, position: 3, props: SENT },
};
const current = computed(() => STEP[props.step]);
const isDriver = props.step === 'driver';
const form = isDriver
  ? formValues('inventory', { ...props.sample.form, ...props.sample.driver })
  : formValues('contract', props.sample.form);
const maker = {
  changed: ref([]),
  chatFiles: ref(null),
  checkFailed: ref(false),
  checking: ref(false),
  checks: ref(isDriver ? {} : props.sample.checks),
  draftFiles: ref([]),
  emails: reactive(props.sample.emails),
  identity: ref(props.sample.identity),
  excluded: ref([]),
  form: reactive(form),
  isNew: ref(true),
  known: ref(null),
  options: reactive({
    days: 3,
    emails: [...props.sample.emails.saved],
    order: 'simultaneous',
  }),
  papers: ref(props.sample.papers),
  progress: ref({ job: 'completed' }),
  reached: ref(Array.from({ length: 8 }, () => Date.now())),
  readNotes: ref([]),
  reading: ref('done'),
  record: ref({}),
  review: ref(props.sample.review),
  checkedAt: ref(''),
  isDraft: ref(false),
  searching: ref(false),
  several: ref(0),
  slow: ref(false),
  stepDone: ref(7),
  stored: ref(form),
  touched: new Set(),
  working: ref(''),
};
</script>

<template>
  <div class="rotta-fin doc-demo">
    <DocSteps :position="current.position" />
    <component :is="current.view" v-bind="current.props" :maker="maker" />
  </div>
</template>

<style scoped>
.doc-demo {
  display: grid;
  gap: 1rem;
  padding: 0 0.5rem;
}
</style>

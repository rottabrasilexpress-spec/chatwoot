<script setup>
import { computed, reactive, ref } from 'vue';
import DocCheckStep from './DocCheckStep.vue';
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
const STEP = {
  check: { view: DocCheckStep, position: 0, props: CONTRACT },
  send: { view: DocSendStep, position: 2 },
  track: { view: DocTrackStep, position: 3, props: CONTRACT },
};
const current = computed(() => STEP[props.step]);
const form = formValues('contract', props.sample.form);
const maker = {
  changed: ref([]),
  chatFiles: ref(null),
  checkFailed: ref(false),
  checking: ref(false),
  checks: ref(props.sample.checks),
  draftFiles: ref([{ name: 'documento' }]),
  excluded: ref([]),
  form: reactive(form),
  isNew: ref(true),
  known: ref(null),
  options: reactive({ days: 3, emails: '', order: 'customer_first' }),
  progress: ref({ job: 'completed' }),
  readNotes: ref([]),
  reading: ref('done'),
  review: ref(props.sample.review),
  seconds: ref(0),
  several: ref(0),
  slow: ref(false),
  stepDone: ref(6),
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

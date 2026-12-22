<script setup>
import { ref, nextTick, onMounted } from 'vue';

const emit = defineEmits(['send']);
const message = ref('');
const textareaRef = ref(null);

const adjustHeight = () => {
  if (!textareaRef.value) return;

  // Reset height to auto to get the correct scrollHeight
  textareaRef.value.style.height = 'auto';
  // Set the height to the scrollHeight
  textareaRef.value.style.height = `${textareaRef.value.scrollHeight}px`;
};

const sendMessage = () => {
  if (!message.value.trim()) return;
  emit('send', message.value);
  message.value = '';
  // Reset textarea height after sending
  nextTick(adjustHeight);
};

const handleInput = () => {
  nextTick(adjustHeight);
};

const handleEnterKey = event => {
  if (event.isComposing) return;
  event.preventDefault();
  sendMessage();
};

onMounted(() => {
  nextTick(adjustHeight);
});
</script>

<template>
  <form class="relative" @submit.prevent="sendMessage">
    <textarea
      ref="textareaRef"
      v-model="message"
      :placeholder="$t('CAPTAIN.COPILOT.SEND_MESSAGE')"
      class="w-full reset-base bg-n-solid-1 ltr:pl-4 ltr:pr-12 rtl:pl-12 rtl:pr-4 py-3 min-h-[2.875rem] text-[0.8125rem] leading-5 border border-n-strong rounded-2xl shadow-sm transition-[border-color,box-shadow] duration-150 placeholder:text-n-slate-10 focus:outline-none focus:border-[rgb(var(--brand))] focus:shadow-[0_0_0_3px_var(--mac-focus)] resize-none overflow-y-auto max-h-[200px] mb-0 text-n-slate-12"
      rows="1"
      @input="handleInput"
      @keydown.enter.exact="handleEnterKey"
    />
    <button
      class="absolute ltr:right-[0.4375rem] rtl:left-[0.4375rem] bottom-[0.4375rem] h-8 w-8 rounded-full flex items-center justify-center transition-colors duration-150"
      :class="
        message.trim()
          ? 'bg-[rgb(var(--brand))] text-white hover:brightness-90'
          : 'bg-n-alpha-2 text-n-slate-10'
      "
      type="submit"
      :disabled="!message.trim()"
      :aria-label="$t('CAPTAIN.COPILOT.SEND_MESSAGE')"
    >
      <i class="i-lucide-arrow-up size-4" aria-hidden="true" />
    </button>
  </form>
</template>

<script setup>
defineProps({
  message: {
    type: Object,
    required: true,
  },
});
</script>

<template>
  <div class="flex flex-col items-end gap-1 pl-8">
    <div
      class="max-w-full rounded-[1.125rem] rounded-br-md bg-[rgb(var(--brand))] px-3.5 py-2 text-[0.8125rem] leading-5 text-white break-words whitespace-pre-wrap"
    >
      {{ message.content }}
    </div>
    <span
      class="px-1 text-[0.6875rem] leading-4 text-n-slate-10"
      :title="message.author_email"
    >
      {{ message.author_name || $t('CAPTAIN.COPILOT.YOU') }}
    </span>
  </div>
</template>

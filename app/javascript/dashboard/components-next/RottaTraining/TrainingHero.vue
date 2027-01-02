<script setup>
import { onMounted } from 'vue';

// The move on the road, from one home to the other. One movement, once.
defineProps({ arrived: { type: Boolean, default: false } });
const emit = defineEmits(['ready']);
onMounted(() => emit('ready'));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <svg
    class="th"
    :class="{ 'is-arrived': arrived }"
    viewBox="0 0 760 250"
    role="img"
    :aria-label="
      arrived
        ? 'O caminhão da Rotta chegou à casa nova'
        : 'O caminhão da Rotta sai de uma casa para outra'
    "
  >
    <rect width="760" height="250" rx="22" class="th__sky" />
    <circle cx="610" cy="66" r="26" class="th__sun" />
    <path
      class="th__far"
      d="M0 168 C110 104 190 118 290 150 S470 86 570 128 690 110 760 134 V250 H0Z"
    />
    <path
      class="th__near"
      d="M0 194 C130 160 260 184 390 176 S640 152 760 176 V250 H0Z"
    />
    <g
      v-for="[x, lit] in [
        [56, !arrived],
        [632, arrived],
      ]"
      :key="x"
      :transform="`translate(${x} 200)`"
    >
      <path d="M0 0V-42L32 -70 64 -42V0Z" class="th__wall" />
      <path d="M-8 -38 32 -73 72 -38" class="th__roof" />
      <path d="M25 0V-24H41V0Z" class="th__door" />
      <path
        d="M9 -36H21V-25H9ZM43 -36H55V-25H43Z"
        :class="lit ? 'th__lit' : 'th__dark'"
      />
    </g>
    <path
      d="M0 200H760V228a22 22 0 0 1 -22 22H22A22 22 0 0 1 0 228Z"
      class="th__road"
    />
    <path d="M14 226H746" class="th__line" />
    <g class="th__truck">
      <path d="M0 0V-54H88V0Z" fill="#fff" />
      <path d="M92 0V-38H118L136 -18V0Z" fill="#f27914" />
      <path d="M101 -31H115L127 -17H101Z" fill="#0b2446" />
      <path d="M0 -4H136" stroke="#0b2446" stroke-width="6" />
      <text x="44" y="-22" text-anchor="middle">ROTTA</text>
      <g v-for="x in [24, 112]" :key="x" :transform="`translate(${x} 1)`">
        <circle r="11.5" fill="#16202e" />
        <g class="th__wheel">
          <circle r="5" fill="#c9cfd8" />
          <path d="M-4 0H4M0 -4V4" stroke="#16202e" stroke-width="1.5" />
        </g>
      </g>
    </g>
  </svg>
</template>

<style scoped>
.th {
  display: block;
  width: 100%;
  height: auto;
}

.th__sky {
  fill: #dfeaf3;
}

.th__sun {
  fill: #f5b65c;
}

.th__far {
  fill: #9fb9c9;
}

.th__near {
  fill: #6f93a5;
}

.th__wall {
  fill: #fbf4e8;
}

.th__roof {
  fill: none;
  stroke: #c2592c;
  stroke-linecap: round;
  stroke-linejoin: round;
  stroke-width: 9;
}

.th__door {
  fill: #0b2446;
}

.th__lit {
  fill: #ffc968;
}

.th__dark {
  fill: #a9b6bf;
}

.th__road {
  fill: #27313c;
}

.th__line {
  stroke: #e9eef2;
  stroke-dasharray: 24 18;
  stroke-width: 3;
  opacity: 0.6;
}

.th__truck {
  transform: translate(310px, 212px);
  animation: th-go 2600ms cubic-bezier(0.22, 0.8, 0.3, 1);
}

.th__truck text {
  font-size: 18px;
  font-weight: 800;
  letter-spacing: 0.02em;
  fill: #0b2446;
}

.is-arrived .th__truck {
  transform: translate(478px, 212px);
}

.th__wheel {
  animation: th-roll 2600ms cubic-bezier(0.22, 0.8, 0.3, 1);
}

.dark .th__sky {
  fill: #16222f;
}

.dark .th__sun {
  fill: #e9e4d4;
}

.dark .th__far {
  fill: #2b4152;
}

.dark .th__near {
  fill: #223542;
}

.dark .th__road {
  fill: #10161c;
}

@keyframes th-go {
  from {
    transform: translate(-150px, 212px);
  }
}

@keyframes th-roll {
  from {
    transform: rotate(-1100deg);
  }
}

@media (prefers-reduced-motion: reduce) {
  .th__truck,
  .th__wheel {
    animation: none;
  }
}
</style>

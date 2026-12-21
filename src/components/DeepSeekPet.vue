<script setup>
import deepseekPet from '@/assets/ai/gif/deepseek-pet.webp'

defineProps({
  href: {
    type: String,
    default: 'https://chat.deepseek.com/'
  },
  ariaLabel: {
    type: String,
    default: '打开 DeepSeek 对话'
  }
})
</script>

<template>
  <a class="deepseek-pet" :href="href" target="_blank" rel="noopener noreferrer" :aria-label="ariaLabel">
    <span class="deepseek-pet__frame" aria-hidden="true">
      <img :src="deepseekPet" alt="" draggable="false" />
    </span>
  </a>
</template>

<style scoped lang="scss">
.deepseek-pet {
  --pet-ease: cubic-bezier(0.22, 1, 0.36, 1);
  position: fixed;
  right: clamp(14px, 2.8vw, 34px);
  bottom: clamp(16px, 3vh, 28px);
  z-index: 15;
  display: block;
  width: clamp(88px, 8.5vw, 112px);
  border: none;
  outline: none;
  box-shadow: none;
  animation: deepseek-pet-float 3.6s ease-in-out infinite;
  will-change: transform;

  @include mobile {
    right: 12px;
    bottom: 14px;
    width: 86px;
  }

  &__frame {
    display: block;
    border: none;
    background: transparent;
    box-shadow: none;
    transition: transform 0.35s var(--pet-ease);

    img {
      display: block;
      width: 100%;
      height: auto;
      border: none;
      box-shadow: none;
      user-select: none;
      pointer-events: none;
    }
  }

  &:hover &__frame,
  &:focus-visible &__frame {
    transform: translateY(-5px) rotate(-2deg);
  }

  &:active &__frame {
    transform: translateY(-1px) rotate(-0.5deg);
  }

  @media (prefers-reduced-motion: reduce) {
    animation: none;

    &__frame {
      transition: none;
    }

    &:hover &__frame,
    &:focus-visible &__frame,
    &:active &__frame {
      transform: none;
    }
  }
}

@keyframes deepseek-pet-float {
  0%,
  100% {
    transform: translateY(0);
  }

  50% {
    transform: translateY(-7px);
  }
}
</style>

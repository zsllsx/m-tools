<script setup>
import { computed, ref } from 'vue'
import { Search } from '@element-plus/icons-vue'
import { aiChatGroups, aiChats, getAiChatGroupName } from '@/config/aiChats'
import DeepSeekPet from '@/components/DeepSeekPet.vue'

const keyword = ref('')
const activeGroup = ref('all')
const failedLogos = ref(new Set())
const failedImages = ref(new Set())

function hasLogo(item) {
  return Boolean(item.logo) && !failedLogos.value.has(item.id)
}

function markLogoError(id) {
  failedLogos.value = new Set([...failedLogos.value, id])
}

function hasImage(item) {
  return Boolean(item.image) && !failedImages.value.has(item.id)
}

function markImageError(id) {
  failedImages.value = new Set([...failedImages.value, id])
}

const groupOptions = computed(() => [{ key: 'all', name: '全部' }, ...aiChatGroups])

const normalizedKeyword = computed(() => keyword.value.trim().toLowerCase())

const orderedChats = computed(() => [
  ...aiChats.filter((item) => Boolean(item.image)),
  ...aiChats.filter((item) => !item.image)
])

const filteredChats = computed(() =>
  orderedChats.value.filter((item) => {
    if (activeGroup.value !== 'all' && !item.groups.includes(activeGroup.value)) return false
    if (!normalizedKeyword.value) return true

    const haystack = [
      item.name,
      item.company,
      item.desc,
      item.pricing,
      ...item.groups.map(getAiChatGroupName),
      ...item.tags
    ]
      .join(' ')
      .toLowerCase()
    return haystack.includes(normalizedKeyword.value)
  })
)

function countOf(key) {
  if (key === 'all') return aiChats.length
  return aiChats.filter((item) => item.groups.includes(key)).length
}

function resetFilters() {
  keyword.value = ''
  activeGroup.value = 'all'
}

const deepseekUrl =
  aiChats.find((item) => item.id === 'deepseek')?.url || 'https://chat.deepseek.com/'
</script>

<template>
  <div class="ai-page">
    <div class="ai-page__inner">
      <header class="hero">
        <div class="hero__main">
          <p class="hero__eyebrow">AI 快捷入口</p>
          <h1 class="hero__title">AI 对话导航</h1>
          <p class="hero__desc">
            聚合国内热门免费 AI 对话助手，按场景筛选或搜索，点击卡片即可直达对应官网。
          </p>
        </div>

        <div class="hero__search">
          <el-input
            v-model="keyword"
            size="large"
            clearable
            :prefix-icon="Search"
            placeholder="搜索产品、公司或擅长场景"
            aria-label="搜索 AI 对话助手"
          />
        </div>
      </header>

      <div class="toolbar">
        <div class="chips" role="group" aria-label="按使用场景筛选">
          <button
            v-for="item in groupOptions"
            :key="item.key"
            type="button"
            class="chip"
            :class="{ 'is-active': activeGroup === item.key }"
            :aria-pressed="activeGroup === item.key"
            @click="activeGroup = item.key"
          >
            {{ item.name }}
            <em>{{ countOf(item.key) }}</em>
          </button>
        </div>
        <span class="toolbar__count">
          共 <b>{{ filteredChats.length }}</b> / {{ aiChats.length }} 个入口
        </span>
      </div>

      <div v-if="filteredChats.length" class="grid">
        <a
          v-for="item in filteredChats"
          :key="item.id"
          class="ai-card"
          :href="item.url"
          target="_blank"
          rel="noopener noreferrer"
        >
          <div class="ai-card__main">
            <div class="ai-card__body">
              <div class="ai-card__head">
                <span
                  class="ai-card__icon"
                  :class="{ 'ai-card__icon--logo': hasLogo(item) }"
                  aria-hidden="true"
                >
                  <img
                    v-if="hasLogo(item)"
                    :src="item.logo"
                    alt=""
                    loading="lazy"
                    @error="markLogoError(item.id)"
                  />
                  <template v-else>{{ item.badge }}</template>
                </span>
                <div class="ai-card__meta">
                  <h2 class="ai-card__title">{{ item.name }}</h2>
                  <p class="ai-card__company">{{ item.company }}</p>
                </div>
              </div>

              <p class="ai-card__desc">{{ item.desc }}</p>

              <div class="ai-card__tags">
                <span
                  v-for="group in item.groups"
                  :key="group"
                  class="ai-card__tag ai-card__tag--scene"
                >
                  {{ getAiChatGroupName(group) }}
                </span>
                <span v-for="tag in item.tags" :key="tag" class="ai-card__tag">{{ tag }}</span>
              </div>
            </div>

            <div v-if="hasImage(item)" class="ai-card__figure" aria-hidden="true">
              <img
                :src="item.image"
                alt=""
                loading="lazy"
                @error="markImageError(item.id)"
              />
            </div>
          </div>
        </a>
      </div>

      <el-empty v-else description="没有找到匹配的 AI 助手，换个关键词或场景试试">
        <el-button type="primary" plain @click="resetFilters">重置筛选</el-button>
      </el-empty>

      <p class="note">
        说明：以上入口均跳转至对应产品官网，与本站无隶属关系；产品名称与图标归其所属公司所有，仅作入口标识；各产品免费额度、会员价格与模型版本可能调整，请以官网实际页面为准。
      </p>
    </div>

    <DeepSeekPet :href="deepseekUrl" />
  </div>
</template>

<style scoped lang="scss">
.ai-page {
  height: 100%;
  min-height: 0;
  padding: 16px 24px 32px;
  overflow-y: auto;

  @include tablet {
    height: auto;
    padding: 16px;
    overflow: visible;
  }

  &__inner {
    width: 100%;
    max-width: 1280px;
    margin: 0 auto;
  }
}

.hero {
  @include card-surface;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 18px 24px;
  padding: 22px 24px;
  overflow: hidden;
  background-image: var(--mt-hero-bg);

  @include mobile {
    padding: 18px 16px;
  }

  &__main {
    flex: 1 1 380px;
    min-width: 0;
  }

  &__eyebrow {
    color: var(--el-color-primary);
    font-size: 12px;
    font-weight: 600;
    letter-spacing: 0.08em;
  }

  &__title {
    margin-top: 4px;
    font-size: 24px;
    font-weight: 700;
    letter-spacing: -0.2px;
  }

  &__desc {
    max-width: 640px;
    margin-top: 6px;
    color: var(--el-text-color-secondary);
    font-size: 13px;
    line-height: 1.7;
  }

  &__search {
    flex: 0 1 340px;
    min-width: 220px;

    @include mobile {
      flex-basis: 100%;
      min-width: 0;
    }

    :deep(.el-input__wrapper) {
      padding: 2px 14px;
      border-radius: 999px;
    }
  }
}

.toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px 16px;
  margin: 16px 0 14px;

  &__count {
    flex-shrink: 0;
    margin-left: auto;
    color: var(--el-text-color-placeholder);
    font-size: 12px;

    b {
      color: var(--el-color-primary);
    }
  }
}

.chips {
  display: flex;
  flex: 1 1 320px;
  flex-wrap: wrap;
  gap: 8px;
  min-width: 0;
}

.chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 13px;
  border: 1px solid var(--el-border-color-lighter);
  border-radius: 999px;
  background-color: var(--el-bg-color-overlay);
  color: var(--el-text-color-regular);
  font-size: 12.5px;
  cursor: pointer;
  transition: color $duration $ease, border-color $duration $ease, background-color $duration $ease,
    box-shadow $duration $ease;

  &:hover {
    border-color: var(--el-color-primary-light-5);
    color: var(--el-color-primary);
  }

  &.is-active {
    border-color: transparent;
    background: $gradient-primary;
    box-shadow: var(--mt-shadow-chip);
    color: #fff;
  }

  em {
    font-size: 11px;
    font-style: normal;
    opacity: 0.7;
  }
}

.grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 14px;

  @include tablet {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  @include mobile {
    grid-template-columns: 1fr;
  }
}

.ai-card {
  @include card-surface;
  --card-ease: cubic-bezier(0.22, 1, 0.36, 1);
  display: flex;
  flex-direction: column;
  gap: 10px;
  padding: 16px;
  outline: none;
  transition: transform 0.4s var(--card-ease), box-shadow 0.4s var(--card-ease),
    border-color 0.4s var(--card-ease);

  &:hover,
  &:focus-visible {
    border-color: var(--el-color-primary-light-5);
    box-shadow: var(--mt-shadow-card);
    transform: translateY(-4px);
  }

  &:focus-visible {
    outline: 2px solid var(--el-color-primary);
    outline-offset: 2px;
  }

  &__main {
    display: flex;
    flex: 1;
    align-items: flex-start;
    gap: 12px;
    min-width: 0;
  }

  &__body {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  &__head {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  &__icon {
    display: grid;
    flex-shrink: 0;
    place-items: center;
    width: 42px;
    height: 42px;
    overflow: hidden;
    border-radius: $radius-md;
    background: linear-gradient(135deg, var(--el-color-primary-light-8), var(--el-color-primary-light-9));
    color: var(--el-color-primary);
    font-size: 15px;
    font-weight: 700;
    letter-spacing: 0.3px;

    &--logo {
      padding: 4px;
      background: #fff;
      box-shadow: inset 0 0 0 1px rgba(0, 0, 0, 0.06);

      img {
        display: block;
        width: 100%;
        height: 100%;
        object-fit: contain;
        border-radius: 6px;
      }
    }
  }

  &__meta {
    flex: 1;
    min-width: 0;
  }

  &__title {
    @include ellipsis(1);
    font-size: 15px;
    font-weight: 600;
    letter-spacing: 0.2px;
  }

  &__company {
    @include ellipsis(1);
    margin-top: 2px;
    color: var(--el-text-color-placeholder);
    font-size: 11px;
  }

  &__desc {
    flex: 1;
    color: var(--el-text-color-secondary);
    font-size: 12.5px;
    line-height: 1.75;
  }

  &__tags {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  &__tag {
    padding: 2px 8px;
    border-radius: 999px;
    background-color: var(--el-fill-color-light);
    color: var(--el-text-color-secondary);
    font-size: 11px;
    line-height: 1.6;
    white-space: nowrap;

    &--scene {
      background-color: var(--el-color-primary-light-9);
      color: var(--el-color-primary);
      font-weight: 500;
    }
  }

  &__figure {
    flex: 0 0 126px;
    width: 126px;
    aspect-ratio: 9 / 16;
    overflow: hidden;
    border-radius: 13px;
    background: #fff;
    transform-origin: center center;
    transition: transform 0.55s var(--card-ease);

    @include tablet {
      flex-basis: 116px;
      width: 116px;
    }

    @include mobile {
      flex-basis: 104px;
      width: 104px;
    }

    img {
      display: block;
      width: 100%;
      height: 100%;
      object-fit: cover;
      object-position: center top;
    }
  }

  &:hover &__figure,
  &:focus-visible &__figure {
    transform: scale(1.08);
  }

  @media (prefers-reduced-motion: reduce) {
    &,
    &__figure {
      transition: none;
    }

    &:hover,
    &:focus-visible {
      transform: none;
    }

    &:hover &__figure,
    &:focus-visible &__figure {
      transform: none;
    }
  }
}

.note {
  margin-top: 16px;
  color: var(--el-text-color-placeholder);
  font-size: 11px;
  line-height: 1.7;
}
</style>

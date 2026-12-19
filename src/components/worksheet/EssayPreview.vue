<script setup>
import { computed } from 'vue'
import {
  ESSAY_DEFAULT_OPTIONS,
  GRID_LIMITS,
  PAPER_CONTENT_WIDTH,
  PAPER_HEIGHT,
  PAPER_PADDING,
  PAPER_WIDTH,
  getCountHints,
  getGridMetrics,
  hasRichContent,
  normalizeGridValue
} from '@/utils/essay'

/**
 * 作文纸预览（A4）：顶部为富文本作文题目，下方按「列 × 行」生成方格，
 * 字数提示直接标注在纸张右侧页边距内，不占用格子宽度。纯展示组件，缩放由外层页面负责。
 */
const props = defineProps({
  /** 题目富文本 HTML（RichTextEditor 的输出） */
  promptHtml: { type: String, default: '' },
  /** 版式与格子配置，字段见 utils/essay.js */
  options: { type: Object, required: true }
})

const columns = computed(() =>
  normalizeGridValue(props.options.columns, GRID_LIMITS.columns, ESSAY_DEFAULT_OPTIONS.columns)
)
const rows = computed(() =>
  normalizeGridValue(props.options.rows, GRID_LIMITS.rows, ESSAY_DEFAULT_OPTIONS.rows)
)
const showCount = computed(() => Boolean(props.options.showCount))
const countMode = computed(() => props.options.countMode || ESSAY_DEFAULT_OPTIONS.countMode)
const showTianzige = computed(() =>
  props.options.showTianzige === undefined
    ? ESSAY_DEFAULT_OPTIONS.showTianzige
    : Boolean(props.options.showTianzige)
)

const columnIndexes = computed(() => Array.from({ length: columns.value }, (_, index) => index))
const rowIndexes = computed(() => Array.from({ length: rows.value }, (_, index) => index))

const hasPrompt = computed(() => hasRichContent(props.promptHtml))

const hints = computed(() =>
  showCount.value ? getCountHints(columns.value, rows.value, countMode.value) : []
)
const metrics = computed(() => getGridMetrics(columns.value))

const paperStyle = computed(() => ({
  width: `${PAPER_WIDTH}px`,
  minHeight: `${PAPER_HEIGHT}px`,
  padding: `${PAPER_PADDING.y}px ${PAPER_PADDING.x}px`,
  '--essay-line': props.options.lineColor || ESSAY_DEFAULT_OPTIONS.lineColor
}))

const gridStyle = computed(() => ({
  width: `${metrics.value.gridWidth}px`,
  gridTemplateColumns: `repeat(${columns.value}, minmax(0, 1fr))`
}))

const cellStyle = computed(() => ({ height: `${metrics.value.cellSize}px` }))

/** 提示栏落在纸张右侧页边距内，完全在格子内容区之外 */
const hintsStyle = computed(() => ({
  left: `${PAPER_CONTENT_WIDTH + 5}px`,
  width: `${PAPER_PADDING.x - 9}px`
}))

function hintStyle(hint) {
  return { top: `${hint.row * metrics.value.cellSize - 3}px` }
}
</script>

<template>
  <div class="paper" :style="paperStyle">
    <div v-if="hasPrompt" class="paper__prompt">
      <div class="prompt-body" v-html="promptHtml"></div>
    </div>

    <div class="paper__grid-wrap" :style="{ width: `${PAPER_CONTENT_WIDTH}px` }">
      <div class="paper__grid" :style="gridStyle">
        <template v-for="row in rowIndexes" :key="row">
          <span
            v-for="column in columnIndexes"
            :key="column"
            class="paper__cell"
            :class="{ 'paper__cell--tian': showTianzige }"
            :style="cellStyle"
          >
            <template v-if="showTianzige">
              <i class="paper__cell-line paper__cell-line--h"></i>
              <i class="paper__cell-line paper__cell-line--v"></i>
            </template>
          </span>
        </template>
      </div>

      <div v-if="hints.length" class="paper__hints" :style="hintsStyle" aria-hidden="true">
        <span
          v-for="hint in hints"
          :key="`${hint.row}-${hint.count}`"
          class="paper__hint"
          :style="hintStyle(hint)"
        >
          {{ hint.count }}
        </span>
      </div>
    </div>
  </div>
</template>

<style scoped lang="scss">
.paper {
  position: relative;
  box-sizing: border-box;
  background-color: #ffffff;
  color: #2b2b2b;
}

.paper__prompt {
  margin-bottom: 22px;
}

.prompt-body {
  color: #2b2b2b;
  font-family: $font-sans;
  font-size: 14px;
  line-height: 1.75;
  word-break: break-word;

  :deep(p) {
    margin: 0 0 6px;
  }

  :deep(p:last-child) {
    margin-bottom: 0;
  }

  :deep(h1),
  :deep(h2),
  :deep(h3),
  :deep(h4) {
    margin: 4px 0 6px;
    font-weight: 700;
    line-height: 1.4;
  }

  :deep(h1) {
    font-size: 2em;
  }

  :deep(h2) {
    font-size: 1.5em;
  }

  :deep(h3) {
    font-size: 1.17em;
  }

  :deep(h4) {
    font-size: 1em;
  }

  :deep(ol) {
    margin: 0 0 6px;
    padding-left: 1.5em;
    list-style: decimal;
  }

  :deep(ul) {
    margin: 0 0 6px;
    padding-left: 1.5em;
    list-style: disc;
  }

  :deep(li) {
    margin: 2px 0;
  }

  :deep(blockquote) {
    margin: 6px 0;
    padding: 2px 0 2px 12px;
    border-left: 3px solid #d8d8d8;
    color: #555555;
  }

  :deep(a) {
    color: #2f5fd0;
    text-decoration: underline;
  }

  :deep(img) {
    display: inline-block;
    max-width: 100%;
    height: auto;
    margin: 6px 0;
    border-radius: 4px;
    vertical-align: middle;
  }

  :deep(strong) {
    font-weight: 700;
  }

  :deep(.ql-align-center) {
    text-align: center;
  }

  :deep(.ql-align-right) {
    text-align: right;
  }

  :deep(.ql-align-justify) {
    text-align: justify;
  }

  :deep(.ql-size-small) {
    font-size: 0.75em;
  }

  :deep(.ql-size-large) {
    font-size: 1.5em;
  }

  :deep(.ql-size-huge) {
    font-size: 2.5em;
  }

  :deep(.ql-font-song) {
    font-family: 'Songti SC', SimSun, NSimSun, STSong, serif;
  }

  :deep(.ql-font-kai) {
    font-family: 'Kaiti SC', KaiTi, STKaiti, 'KaiTi_GB2312', 'Songti SC', serif;
  }

  :deep(.ql-font-hei) {
    font-family: 'PingFang SC', 'Heiti SC', SimHei, 'Microsoft YaHei', sans-serif;
  }
}

.paper__grid-wrap {
  position: relative;
}

.paper__grid {
  display: grid;
  box-sizing: border-box;
  border-top: 1px solid var(--essay-line);
  border-left: 1px solid var(--essay-line);
}

.paper__cell {
  position: relative;
  display: block;
  box-sizing: border-box;
  border-right: 1px solid var(--essay-line);
  border-bottom: 1px solid var(--essay-line);
  background-color: #ffffff;
}

/* 田字格内部虚线十字，与 WorksheetPreview.vue 的 .cell__line 保持一致 */
.paper__cell-line {
  position: absolute;
  pointer-events: none;
}

.paper__cell-line--h {
  top: 50%;
  right: 5%;
  left: 5%;
  border-top: 1px dashed #cdcdcd;
}

.paper__cell-line--v {
  top: 5%;
  bottom: 5%;
  left: 50%;
  border-left: 1px dashed #cdcdcd;
}

.paper__hints {
  position: absolute;
  top: 0;
  bottom: 0;
  pointer-events: none;
}

.paper__hint {
  position: absolute;
  left: 0;
  color: #8f8f8f;
  color: color-mix(in srgb, var(--essay-line) 70%, #1f1f1f);
  font-family: $font-sans;
  font-size: 10px;
  line-height: 1;
  white-space: nowrap;
  transform: translateY(-100%);
}
</style>

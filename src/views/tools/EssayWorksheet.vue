<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { Delete, Download, RefreshLeft } from '@element-plus/icons-vue'
import { ElMessage } from 'element-plus'
import 'element-plus/theme-chalk/el-message.css'
import { toPng } from 'html-to-image'
import RichTextEditor from '@/components/RichTextEditor.vue'
import EssayPreview from '@/components/worksheet/EssayPreview.vue'
import { downloadDataUrl, timestamp } from '@/utils/download'
import {
  COUNT_MODES,
  ESSAY_DEFAULT_OPTIONS,
  GRID_LIMITS,
  GRID_PRESETS,
  LINE_COLOR_PRESETS,
  PAPER_HEIGHT,
  PAPER_WIDTH,
  SAMPLE_PROMPT,
  normalizeGridValue
} from '@/utils/essay'

/** 作文题目富文本（HTML） */
const promptHtml = ref(SAMPLE_PROMPT)
/** 作文格子配置 */
const options = reactive({ ...ESSAY_DEFAULT_OPTIONS })
const exporting = ref(false)

/** 预览缩放相关 */
const previewRef = ref(null)
const scrollRef = ref(null)
const scalerRef = ref(null)
const paperRef = ref(null)
const scale = ref(1)
const paperHeight = ref(PAPER_HEIGHT)

/** 传入预览的配置做一次范围归一化，避免输入框暂态值导致渲染异常 */
const normalizedOptions = computed(() => ({
  ...options,
  columns: normalizeGridValue(options.columns, GRID_LIMITS.columns, ESSAY_DEFAULT_OPTIONS.columns),
  rows: normalizeGridValue(options.rows, GRID_LIMITS.rows, ESSAY_DEFAULT_OPTIONS.rows)
}))

const gridSummary = computed(() => {
  const { columns, rows } = normalizedOptions.value
  return `${columns} 列 × ${rows} 行 = ${columns * rows} 字`
})

const countHint = computed(() => {
  if (!options.showCount) return '已关闭字数提示，格子占满整页宽度。'
  if (options.countMode === 'hundred') {
    const { columns, rows } = normalizedOptions.value
    if (columns * rows < 100) return '不足 100 字暂不显示提示，可增加行数或改用「每行末尾」。'
    return '每满 100 字在右侧页边标注累计字数。'
  }
  return '在每一行右侧页边标注累计字数。'
})

const stageStyle = computed(() => ({
  width: `${Math.round(PAPER_WIDTH * scale.value)}px`,
  height: `${Math.round(paperHeight.value * scale.value)}px`
}))

const scaleText = computed(() => `${Math.round(scale.value * 100)}%`)

function clampGrid(key) {
  options[key] = normalizeGridValue(options[key], GRID_LIMITS[key], ESSAY_DEFAULT_OPTIONS[key])
}

function isPresetActive(preset) {
  return normalizedOptions.value.columns === preset.columns && normalizedOptions.value.rows === preset.rows
}

function applyPreset(preset) {
  options.columns = preset.columns
  options.rows = preset.rows
}

function loadSample() {
  promptHtml.value = SAMPLE_PROMPT
}

/** 按容器宽度换算缩放比例，A4 宽度 794px */
function updateScale() {
  const el = scrollRef.value
  if (!el) return

  const available = el.clientWidth - 48
  if (available <= 0) return

  scale.value = Math.min(1, Math.max(0.2, available / PAPER_WIDTH))
}

/** 记录纸张实际高度（内容多时会超出 A4 高度） */
function measurePaper() {
  if (!scalerRef.value) return
  paperHeight.value = scalerRef.value.offsetHeight || PAPER_HEIGHT
}

async function exportImage() {
  exporting.value = true
  await nextTick()

  try {
    await document.fonts?.ready

    const dataUrl = await toPng(paperRef.value, {
      pixelRatio: 3,
      cacheBust: true,
      backgroundColor: '#ffffff'
    })

    downloadDataUrl(dataUrl, `作文题-${timestamp()}.png`)
    ElMessage.success('图片已导出')
  } catch (error) {
    console.error(error)
    ElMessage.error('导出失败，请重试或改用 Chrome / Edge 浏览器')
  } finally {
    exporting.value = false
    nextTick(measurePaper)
  }
}

let observer

onMounted(() => {
  updateScale()
  measurePaper()

  observer = new ResizeObserver(() => {
    updateScale()
    measurePaper()
  })
  if (scrollRef.value) observer.observe(scrollRef.value)
  if (scalerRef.value) observer.observe(scalerRef.value)
})

onBeforeUnmount(() => {
  observer?.disconnect()
})

watch(
  () => [
    promptHtml.value,
    options.columns,
    options.rows,
    options.showCount,
    options.countMode
  ],
  () => nextTick(measurePaper)
)
</script>

<template>
  <div class="essay">
    <aside class="panel">
      <section class="card">
        <header class="card__head">
          <h2 class="card__title">作文题目</h2>
          <div class="card__tools">
            <el-button text size="small" :icon="RefreshLeft" @click="loadSample">载入示例</el-button>
            <el-button text size="small" :icon="Delete" @click="promptHtml = ''">清空</el-button>
          </div>
        </header>

        <p class="card__hint">
          支持字体、字号、标题、加粗、颜色、对齐、列表、引用与图片；图片可拖动右下角调整大小，并在浮层中设置对齐位置。
        </p>

        <RichTextEditor
          v-model="promptHtml"
          :height="220"
          placeholder="输入作文题目与写作要求……"
        />
      </section>

      <section class="card">
        <header class="card__head">
          <h2 class="card__title">作文格子</h2>
          <el-tag size="small" effect="plain" round>{{ gridSummary }}</el-tag>
        </header>

        <p class="card__hint">A4 纸宽，格子随列数自动适配，一格一字。</p>

        <div class="grid-size">
          <div class="grid-size__item">
            <span class="grid-size__label">列数</span>
            <el-input-number
              v-model="options.columns"
              :min="GRID_LIMITS.columns.min"
              :max="GRID_LIMITS.columns.max"
              :step="1"
              :precision="0"
              step-strictly
              size="small"
              controls-position="right"
              @change="clampGrid('columns')"
            />
          </div>
          <span class="grid-size__times">×</span>
          <div class="grid-size__item">
            <span class="grid-size__label">行数</span>
            <el-input-number
              v-model="options.rows"
              :min="GRID_LIMITS.rows.min"
              :max="GRID_LIMITS.rows.max"
              :step="1"
              :precision="0"
              step-strictly
              size="small"
              controls-position="right"
              @change="clampGrid('rows')"
            />
          </div>
        </div>

        <div class="presets">
          <span class="presets__label">常用规格</span>
          <el-button
            v-for="preset in GRID_PRESETS"
            :key="preset.label"
            size="small"
            :type="isPresetActive(preset) ? 'primary' : ''"
            :plain="!isPresetActive(preset)"
            @click="applyPreset(preset)"
          >
            {{ preset.label }}
          </el-button>
        </div>

        <div class="fields">
          <div class="field field--full">
            <span class="field__label">字数提示</span>
            <el-switch v-model="options.showCount" size="small" />
            <el-select
              v-model="options.countMode"
              size="small"
              class="field__select"
              :disabled="!options.showCount"
            >
              <el-option
                v-for="mode in COUNT_MODES"
                :key="mode.value"
                :label="mode.label"
                :value="mode.value"
              />
            </el-select>
          </div>

          <div class="field field--full">
            <span class="field__label">田字格</span>
            <el-switch v-model="options.showTianzige" size="small" />
            <span class="field__hint">
              {{ options.showTianzige ? '格内带虚线十字，与看拼音写词语一致' : '仅保留方格线，不绘制格内十字' }}
            </span>
          </div>

          <div class="field field--full">
            <span class="field__label">格子颜色</span>
            <el-color-picker v-model="options.lineColor" size="small" :predefine="LINE_COLOR_PRESETS" />
            <span class="field__hint">格子线与字数提示颜色</span>
          </div>
        </div>

        <p class="card__hint card__hint--tight">{{ countHint }}</p>
      </section>
    </aside>

    <div class="preview-area">
      <section ref="previewRef" class="preview">
        <div class="preview__bar">
          <div class="preview__title">
            <span>预览</span>
            <span class="preview__tip">编辑题目或调整格子参数后实时更新</span>
          </div>
          <div class="preview__bar-right">
            <span class="preview__meta">A4 · {{ scaleText }} · {{ gridSummary }}</span>
            <el-button
              type="primary"
              size="small"
              :icon="Download"
              :loading="exporting"
              @click="exportImage"
            >
              导出图片
            </el-button>
          </div>
        </div>

        <div ref="scrollRef" class="preview__scroll">
          <div class="preview__stage" :style="stageStyle">
            <div ref="scalerRef" class="preview__scaler" :style="{ transform: `scale(${scale})` }">
              <div ref="paperRef">
                <EssayPreview :prompt-html="promptHtml" :options="normalizedOptions" />
              </div>
            </div>
          </div>
        </div>
      </section>
    </div>
  </div>
</template>

<style scoped lang="scss">
.essay {
  display: grid;
  grid-template-columns: 372px minmax(0, 1fr);
  grid-template-rows: minmax(0, 1fr);
  gap: 18px;
  width: 100%;
  max-width: 1440px;
  height: 100%;
  min-height: 0;
  margin: 0 auto;
  padding: 16px 24px;
  align-items: stretch;

  @include tablet {
    grid-template-columns: 1fr;
    grid-template-rows: auto;
    height: auto;
    padding: 16px;
    align-items: start;
  }
}

.panel {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-height: 0;
  overflow-y: auto;
  padding-right: 2px;

  @include tablet {
    overflow: visible;
    padding-right: 0;
  }
}

.card {
  @include card-surface;
  padding: 16px;

  &__head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    margin-bottom: 10px;
  }

  &__title {
    font-size: 14px;
    font-weight: 600;
  }

  &__tools {
    display: flex;
    align-items: center;
    gap: 2px;

    .el-button {
      margin-left: 0;
    }
  }

  &__hint {
    margin-bottom: 10px;
    color: var(--el-text-color-secondary);
    font-size: 12px;
    line-height: 1.8;

    &--tight {
      margin: 8px 0 0;
    }
  }
}

.grid-size {
  display: flex;
  align-items: flex-end;
  gap: 10px;
  margin-bottom: 10px;

  &__item {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 4px;
    min-width: 0;
  }

  &__label {
    color: var(--el-text-color-regular);
    font-size: 12px;
  }

  &__times {
    height: 24px;
    color: var(--el-text-color-placeholder);
    font-weight: 600;
    line-height: 24px;
  }

  :deep(.el-input-number) {
    width: 100%;
  }
}

.presets {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  margin-bottom: 10px;

  &__label {
    flex-shrink: 0;
    width: 52px;
    color: var(--el-text-color-regular);
    font-size: 12px;
  }

  .el-button {
    margin-left: 0;
  }
}

.fields {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 8px 10px;
}

.field {
  display: flex;
  align-items: center;
  gap: 6px;
  min-height: 30px;

  &--full {
    grid-column: 1 / -1;
  }

  &__label {
    flex-shrink: 0;
    width: 52px;
    color: var(--el-text-color-regular);
    font-size: 12px;
    white-space: nowrap;
  }

  &__unit {
    color: var(--el-text-color-placeholder);
    font-size: 11px;
  }

  &__hint {
    color: var(--el-text-color-placeholder);
    font-size: 11px;
    line-height: 1.5;
  }

  &__select {
    flex: 1;
    max-width: 140px;
  }

  :deep(.el-input-number) {
    width: 80px;
  }

  :deep(.el-select) {
    width: 100px;
  }

  &__select.el-select {
    width: 140px;
  }
}

.preview-area {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  grid-template-rows: minmax(0, 1fr);
  gap: 16px;
  min-height: 0;
  align-items: stretch;

  @include tablet {
    grid-template-rows: auto;
    gap: 12px;
  }
}

.preview {
  position: relative;
  display: flex;
  flex-direction: column;
  min-height: 0;
  overflow: hidden;
  border: 1px solid var(--el-border-color-lighter);
  border-radius: $radius;
  background-color: var(--el-fill-color-light);

  &__bar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 8px 12px;
    padding: 8px 14px;
    border-bottom: 1px solid var(--el-border-color-lighter);
    background-color: var(--el-bg-color-overlay);
    color: var(--el-text-color-regular);
    font-size: 12px;
  }

  &__title {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  &__tip {
    color: var(--el-text-color-placeholder);
    font-size: 11px;

    @include tablet {
      display: none;
    }
  }

  &__bar-right {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  &__meta {
    color: var(--el-text-color-placeholder);
  }

  &__scroll {
    flex: 1;
    min-height: 0;
    padding: 24px;
    overflow: auto;
  }

  &__stage {
    position: relative;
    overflow: hidden;
    margin: 0 auto;
    border-radius: 2px;
    box-shadow: 0 10px 30px rgba(0, 0, 0, 0.16);
  }

  &__scaler {
    width: 794px;
    transform-origin: top left;
  }

  @include tablet {
    &__scroll {
      flex: none;
      min-height: 380px;
      padding: 16px;
    }
  }
}
</style>

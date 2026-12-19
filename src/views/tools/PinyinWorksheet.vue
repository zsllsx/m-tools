<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { Check, CopyDocument, Delete, Download, MagicStick, RefreshLeft } from '@element-plus/icons-vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import 'element-plus/theme-chalk/el-message.css'
import 'element-plus/theme-chalk/el-message-box.css'
import { toPng } from 'html-to-image'
import WorksheetPreview from '@/components/worksheet/WorksheetPreview.vue'
import doubaoLogo from '@/assets/brand/doubao.png'
import deepseekLogo from '@/assets/brand/deepseek.svg'
import qwenLogo from '@/assets/brand/qwen-light.png'
import qwenDarkLogo from '@/assets/brand/qwen-dark.png'
import { useTheme } from '@/composables/useTheme'
import { copyText } from '@/utils/clipboard'
import { downloadDataUrl, timestamp } from '@/utils/download'
import { setPinyinTone, toneNumberToMark } from '@/utils/pinyin'
import {
  ANSWER_FONTS,
  DEFAULT_OPTIONS,
  IMAGE_EXTRACT_PROMPTS,
  PAPER_HEIGHT,
  PAPER_WIDTH,
  SAMPLE_TEXT,
  parseWorksheet
} from '@/utils/worksheet'

/** 图片提取场景常用 AI 快捷入口（logo 取自各站点官方 favicon） */
const { isDark } = useTheme()
const AI_IMAGE_TOOLS = [
  { name: '豆包', url: 'https://www.doubao.com/chat/', logo: doubaoLogo },
  { name: 'DeepSeek', url: 'https://chat.deepseek.com/', logo: deepseekLogo },
  { name: '千问', url: 'https://www.tongyi.com/', logo: qwenLogo, logoDark: qwenDarkLogo }
]

const toolLogo = (item) => (isDark.value && item.logoDark ? item.logoDark : item.logo)

/** 快捷录入文本 */
const input = ref(SAMPLE_TEXT)
/** 页面样式配置 */
const options = reactive({ ...DEFAULT_OPTIONS })
/** 最近一次合法结果，输入不合法时保持不变 */
const paper = reactive({ sections: [] })
const errors = ref([])
const exporting = ref(false)

/** 预览手动调整状态 */
const edited = ref(false)
const selectedGlyph = ref(null)
const editorRef = ref(null)
const editor = reactive({ visible: false, left: 0, top: 0 })

const TONES = [
  { value: 1, label: '一声' },
  { value: 2, label: '二声' },
  { value: 3, label: '三声' },
  { value: 4, label: '四声' },
  { value: 0, label: '轻声' }
]

/** 题目总词语数 */
const totalWords = computed(() =>
  paper.sections.reduce((total, section) => total + section.items.length, 0)
)

/** 预览缩放相关 */
const scrollRef = ref(null)
const scalerRef = ref(null)
const paperRef = ref(null)
const scale = ref(1)
const paperHeight = ref(PAPER_HEIGHT)

const stageStyle = computed(() => ({
  width: `${Math.round(PAPER_WIDTH * scale.value)}px`,
  height: `${Math.round(paperHeight.value * scale.value)}px`
}))

const scaleText = computed(() => `${Math.round(scale.value * 100)}%`)

const errorText = computed(() => {
  if (!errors.value.length) return ''

  const [first] = errors.value
  const prefix = first.line ? `第 ${first.line} 行：` : ''
  const suffix = errors.value.length > 1 ? `（共 ${errors.value.length} 处问题）` : ''

  return `${prefix}${first.message}${suffix}`
})

/** 当前选中格的编辑字段，直接写回解析结果 */
const editChar = computed({
  get: () => selectedGlyph.value?.char ?? '',
  set: (value) => {
    const glyph = selectedGlyph.value
    if (!glyph) return
    const [first = ''] = Array.from(String(value ?? '').trim())
    if (glyph.char === first) return
    glyph.char = first
    markEdited()
  }
})

const editShowPinyin = computed({
  get: () => {
    const glyph = selectedGlyph.value
    if (!glyph || glyph.pinyin === null) return false
    return glyph.showPinyin !== false
  },
  set: (value) => {
    const glyph = selectedGlyph.value
    if (!glyph || glyph.pinyin === null) return
    glyph.showPinyin = Boolean(value)
    markEdited()
  }
})

const editShowAnswer = computed({
  get: () => {
    const glyph = selectedGlyph.value
    if (!glyph) return false
    return typeof glyph.showAnswer === 'boolean' ? glyph.showAnswer : options.showAnswer
  },
  set: (value) => {
    const glyph = selectedGlyph.value
    if (!glyph || !glyph.hanzi) return
    glyph.showAnswer = Boolean(value)
    markEdited()
  }
})

const editPinyin = computed({
  get: () => selectedGlyph.value?.pinyin ?? '',
  set: (value) => {
    const glyph = selectedGlyph.value
    if (!glyph || glyph.pinyin === null) return
    const raw = String(value ?? '').trim()
    const next = raw ? toneNumberToMark(raw) ?? raw : ''
    if (glyph.pinyin === next) return
    glyph.pinyin = next
    markEdited()
  }
})

const editShowGrid = computed({
  get: () => selectedGlyph.value?.showGrid !== false,
  set: (value) => {
    const glyph = selectedGlyph.value
    if (!glyph) return
    glyph.showGrid = Boolean(value)
    markEdited()
  }
})

function markEdited() {
  edited.value = true
}

function applyTone(tone) {
  const glyph = selectedGlyph.value
  if (!glyph || glyph.pinyin === null || !glyph.pinyin) return
  const next = setPinyinTone(glyph.pinyin, tone)
  if (glyph.pinyin === next) return
  glyph.pinyin = next
  markEdited()
}

function positionEditor(anchor) {
  const rect = anchor.getBoundingClientRect()
  const margin = 8
  const width = editorRef.value?.offsetWidth ?? 288
  const height = editorRef.value?.offsetHeight ?? 268

  const left = Math.max(margin, Math.min(rect.left + rect.width / 2 - width / 2, window.innerWidth - width - margin))
  let top = rect.bottom + 8
  if (top + height > window.innerHeight - margin) {
    top = Math.max(margin, rect.top - height - 8)
  }

  editor.left = Math.round(left)
  editor.top = Math.round(top)
}

function openEditor(glyph, anchor) {
  selectedGlyph.value = glyph
  editor.visible = true

  const rect = anchor.getBoundingClientRect()
  editor.left = Math.round(Math.max(8, Math.min(rect.left, window.innerWidth - 296)))
  editor.top = Math.round(Math.max(8, rect.bottom + 8))

  nextTick(() => positionEditor(anchor))
}

function closeEditor() {
  editor.visible = false
  selectedGlyph.value = null
}

function handleDocClick(event) {
  if (!editor.visible) return
  if (editorRef.value?.contains(event.target)) return
  closeEditor()
}

function handleKeydown(event) {
  if (event.key === 'Escape' && editor.visible) closeEditor()
}

function handleViewportChange() {
  if (editor.visible) closeEditor()
}

function parseNow() {
  const result = parseWorksheet(input.value)
  errors.value = result.errors

  if (result.errors.length) return

  paper.sections = result.sections
  edited.value = false
  closeEditor()
  nextTick(measurePaper)
}

function confirmOverwrite(message) {
  if (!edited.value) return Promise.resolve(true)

  return ElMessageBox.confirm(message, '提示', {
    type: 'warning',
    confirmButtonText: '继续',
    cancelButtonText: '取消'
  })
    .then(() => true)
    .catch(() => false)
}

async function generate() {
  const confirmed = await confirmOverwrite('重新生成预览会覆盖你在预览中手动修改的内容，是否继续？')
  if (!confirmed) return
  parseNow()
}

let observer
onMounted(() => {
  parseNow()
  updateScale()
  measurePaper()

  document.addEventListener('click', handleDocClick)
  document.addEventListener('keydown', handleKeydown)
  window.addEventListener('resize', handleViewportChange)
  window.addEventListener('scroll', handleViewportChange, true)

  observer = new ResizeObserver(() => {
    updateScale()
    measurePaper()
  })
  if (scrollRef.value) observer.observe(scrollRef.value)
  if (scalerRef.value) observer.observe(scalerRef.value)
})

onBeforeUnmount(() => {
  window.clearTimeout(copiedTimer)
  observer?.disconnect()
  document.removeEventListener('click', handleDocClick)
  document.removeEventListener('keydown', handleKeydown)
  window.removeEventListener('resize', handleViewportChange)
  window.removeEventListener('scroll', handleViewportChange, true)
})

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
  if (!totalWords.value) {
    ElMessage.warning('还没有可导出的题目，请先在左侧录入词语')
    return
  }

  if (errors.value.length) {
    ElMessage.info('当前录入存在格式问题，将导出上一次正确的内容')
  }

  // 关闭选中高亮与编辑浮层，避免被截入图片
  closeEditor()
  await nextTick()

  exporting.value = true
  try {
    await document.fonts?.ready

    const dataUrl = await toPng(paperRef.value, {
      pixelRatio: 3,
      cacheBust: true,
      backgroundColor: options.background
    })

    downloadDataUrl(dataUrl, `看拼音写词语-${timestamp()}.png`)
    ElMessage.success('图片已导出')
  } catch (error) {
    console.error(error)
    ElMessage.error('导出失败，请重试或改用 Chrome / Edge 浏览器')
  } finally {
    exporting.value = false
  }
}

async function useSample() {
  const confirmed = await confirmOverwrite('载入示例会覆盖当前录入与预览中的手动修改，是否继续？')
  if (!confirmed) return
  input.value = SAMPLE_TEXT
  parseNow()
}

async function clearInput() {
  const confirmed = await confirmOverwrite('清空会丢弃当前录入与预览中的手动修改，是否继续？')
  if (!confirmed) return
  input.value = ''
  paper.sections = []
  errors.value = []
  edited.value = false
  closeEditor()
}

/** 复制图片提取提示词 */
const promptKey = ref(IMAGE_EXTRACT_PROMPTS[0].key)
/** 提示词内容默认折叠，按需展开查看 */
const promptExpanded = ref(false)
const currentPrompt = computed(
  () => IMAGE_EXTRACT_PROMPTS.find((item) => item.key === promptKey.value)?.prompt ?? ''
)
const promptCopied = ref(false)
let copiedTimer = 0

function changePrompt() {
  promptCopied.value = false
}

async function copyPrompt() {
  const copied = await copyText(currentPrompt.value)

  if (!copied) {
    ElMessage.error('复制失败，请手动选中提示词复制')
    return
  }

  promptCopied.value = true
  ElMessage.success('提示词已复制')

  window.clearTimeout(copiedTimer)
  copiedTimer = window.setTimeout(() => {
    promptCopied.value = false
  }, 1600)
}
</script>

<template>
  <div class="worksheet">
    <aside class="panel">
      <section class="card">
        <header class="card__head">
          <h2 class="card__title">快捷录入</h2>
          <div class="card__tools">
            <el-button text size="small" :icon="RefreshLeft" @click="useSample">载入示例</el-button>
            <el-button text size="small" :icon="Delete" @click="clearInput">清空</el-button>
          </div>
        </header>

        <p class="card__hint">
          <code>#</code> 开头为标题，每个标题开启一段新题目；空格分隔词语或句子（不带空格的整句视为一个整体）；标点会单独占一格且不注音；需要指定拼音时在词语后加括号，声调用数字表示，如
          <code>绿色(lv4 se4)</code>；只给拼音时直接写括号，如 <code>(chun1 tian1)</code>，汉字格留空；在行尾或词语之间加 <code>\n</code> 可手动换行。
        </p>

        <el-input
          v-model="input"
          type="textarea"
          :rows="12"
          resize="none"
          spellcheck="false"
          placeholder="#一、看拼音写词语。&#10;春天 柳树 桃花 燕子"
        />

        <div class="card__generate">
          <el-button type="primary" :icon="MagicStick" @click="generate">生成预览</el-button>
          <el-tag size="small" effect="plain" round>{{ totalWords }} 个词语</el-tag>
        </div>

        <el-alert v-if="errorText" class="card__alert" type="warning" :closable="false" show-icon>
          <template #title>{{ errorText }}</template>
          <template #default>
            {{ totalWords ? '预览已保留上一次正确的内容' : '请修改后重新点击生成预览' }}
          </template>
        </el-alert>
      </section>

      <section class="card">
        <header class="card__head">
          <h2 class="card__title">从图片提取</h2>
          <el-button
            :type="promptCopied ? 'success' : 'primary'"
            size="small"
            :icon="promptCopied ? Check : CopyDocument"
            @click="copyPrompt"
          >
            {{ promptCopied ? '已复制' : '复制提示词' }}
          </el-button>
        </header>

        <p class="card__hint">
          选择模板并复制提示词，和题目图片一起发给 AI，把结果粘贴到左侧录入区后点击「生成预览」。
        </p>

        <div class="prompt__bar">
          <el-radio-group v-model="promptKey" size="small" class="prompt__tabs" @change="changePrompt">
            <el-radio-button v-for="item in IMAGE_EXTRACT_PROMPTS" :key="item.key" :value="item.key">
              {{ item.name }}
            </el-radio-button>
          </el-radio-group>
          <el-button link type="primary" size="small" @click="promptExpanded = !promptExpanded">
            {{ promptExpanded ? '收起' : '查看提示词' }}
          </el-button>
        </div>

        <pre v-show="promptExpanded" class="prompt">{{ currentPrompt }}</pre>

        <div class="prompt__links">
          <span class="prompt__links-label">快捷打开</span>
          <a
            v-for="item in AI_IMAGE_TOOLS"
            :key="item.name"
            class="prompt__link"
            :href="item.url"
            target="_blank"
            rel="noopener noreferrer"
          >
            <img class="prompt__logo" :src="toolLogo(item)" alt="" />
            <span>{{ item.name }}</span>
          </a>
        </div>
      </section>

      <section class="card">
        <header class="card__head">
          <h2 class="card__title">样式配置</h2>
          <el-button text size="small" @click="Object.assign(options, DEFAULT_OPTIONS)">恢复默认</el-button>
        </header>

        <div class="fields">
          <div class="field">
            <span class="field__label">字号</span>
            <el-input-number v-model="options.fontSize" :min="10" :max="28" size="small" controls-position="right" />
            <span class="field__unit">px</span>
          </div>

          <div class="field">
            <span class="field__label">田字格</span>
            <el-input-number v-model="options.cellSize" :min="18" :max="60" size="small" controls-position="right" />
            <span class="field__unit">px</span>
          </div>

          <div class="field">
            <span class="field__label">每行</span>
            <el-input-number v-model="options.columns" :min="2" :max="12" size="small" controls-position="right" />
            <span class="field__unit">个</span>
          </div>

          <div class="field">
            <span class="field__label">对齐</span>
            <el-radio-group v-model="options.align" size="small">
              <el-radio-button value="left">左</el-radio-button>
              <el-radio-button value="center">中</el-radio-button>
              <el-radio-button value="right">右</el-radio-button>
            </el-radio-group>
          </div>

          <div class="field">
            <span class="field__label">字体颜色</span>
            <el-color-picker v-model="options.color" size="small" />
          </div>

          <div class="field">
            <span class="field__label">背景颜色</span>
            <el-color-picker v-model="options.background" size="small" />
          </div>

          <div class="field">
            <span class="field__label">显示答案</span>
            <el-switch v-model="options.showAnswer" size="small" />
          </div>

          <div class="field">
            <span class="field__label">答案字体</span>
            <el-select v-model="options.answerFont" size="small" :disabled="!options.showAnswer">
              <el-option
                v-for="font in ANSWER_FONTS"
                :key="font.key"
                :label="font.name"
                :value="font.key"
                :style="{ fontFamily: font.family }"
              />
            </el-select>
          </div>

          <div class="field">
            <span class="field__label">田字格相连</span>
            <el-switch v-model="options.joinCells" size="small" />
          </div>
        </div>
      </section>
    </aside>

    <section class="preview">
      <div class="preview__bar">
        <div class="preview__title">
          <span>预览</span>
          <span class="preview__tip">点击字格可快捷修改</span>
          <el-tag v-if="edited" size="small" type="warning" effect="plain" round>已手动调整</el-tag>
        </div>
        <div class="preview__bar-right">
          <span class="preview__meta">A4 · {{ scaleText }}</span>
          <el-button type="primary" size="small" :icon="Download" :loading="exporting" @click="exportImage">
            导出图片
          </el-button>
        </div>
      </div>

      <div ref="scrollRef" class="preview__scroll">
        <el-empty v-if="!totalWords" description="在左侧录入词语，点击「生成预览」后在这里查看练习卷" />

        <div v-else class="preview__stage" :style="stageStyle">
          <div ref="scalerRef" class="preview__scaler" :style="{ transform: `scale(${scale})` }">
            <div ref="paperRef">
              <WorksheetPreview
                :sections="paper.sections"
                :options="options"
                :selected-glyph="selectedGlyph"
                @select-glyph="openEditor"
              />
            </div>
          </div>
        </div>
      </div>
    </section>

    <Teleport to="body">
      <div
        v-if="editor.visible && selectedGlyph"
        ref="editorRef"
        class="cell-editor"
        :style="{ left: `${editor.left}px`, top: `${editor.top}px` }"
        @click.stop
      >
        <div class="cell-editor__head">
          <span>编辑字格</span>
          <el-button link size="small" @click="closeEditor">关闭</el-button>
        </div>

        <div class="cell-editor__row">
          <span class="cell-editor__label">文字</span>
          <el-input
            v-model="editChar"
            size="small"
            :placeholder="editShowAnswer ? '输入汉字或标点，可留空' : '答案已隐藏，可开启显示答案'"
          />
        </div>

        <div class="cell-editor__row">
          <span class="cell-editor__label">拼音</span>
          <el-input
            v-model="editPinyin"
            size="small"
            :disabled="selectedGlyph.pinyin === null"
            placeholder="如 chun1 或 chūn"
          />
        </div>

        <div class="cell-editor__tones">
          <span class="cell-editor__label">声调</span>
          <div class="cell-editor__tone-buttons">
            <el-button
              v-for="tone in TONES"
              :key="tone.value"
              plain
              size="small"
              :disabled="selectedGlyph.pinyin === null"
              @click="applyTone(tone.value)"
            >
              {{ tone.label }}
            </el-button>
          </div>
        </div>

        <div v-if="selectedGlyph.pinyin !== null" class="cell-editor__row">
          <span class="cell-editor__label">显示拼音</span>
          <el-switch v-model="editShowPinyin" size="small" />
          <span class="cell-editor__hint">{{ editShowPinyin ? '显示' : '隐藏' }}</span>
        </div>

        <div v-if="selectedGlyph.hanzi" class="cell-editor__row">
          <span class="cell-editor__label">显示答案</span>
          <el-switch v-model="editShowAnswer" size="small" />
          <span class="cell-editor__hint">{{ editShowAnswer ? '显示' : '隐藏' }}</span>
        </div>

        <div class="cell-editor__row">
          <span class="cell-editor__label">田字格</span>
          <el-switch v-model="editShowGrid" size="small" />
          <span class="cell-editor__hint">{{ editShowGrid ? '显示' : '隐藏' }}</span>
        </div>
      </div>
    </Teleport>
  </div>
</template>

<style scoped lang="scss">
.worksheet {
  display: grid;
  grid-template-columns: 372px minmax(0, 1fr);
  gap: 18px;
  max-width: 1440px;
  margin: 0 auto;
  padding: 20px 24px 32px;
  align-items: start;

  @include tablet {
    grid-template-columns: 1fr;
    padding: 16px;
  }
}

.panel {
  position: sticky;
  top: calc($header-height + 16px);
  display: flex;
  flex-direction: column;
  gap: 14px;
  max-height: calc(100vh - #{$header-height} - 32px);
  overflow-y: auto;
  // 滚动条贴边，避免内容被挤压
  padding-right: 2px;

  @include tablet {
    position: static;
    max-height: none;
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

    code {
      padding: 1px 4px;
      border-radius: 4px;
      background-color: var(--el-fill-color-light);
      color: var(--el-color-primary);
      font-family: $font-mono;
      font-size: 11px;
    }
  }

  &__generate {
    display: flex;
    align-items: center;
    gap: 8px;
    margin-top: 10px;

    .el-button {
      flex: 1;
    }

    .el-tag {
      flex-shrink: 0;
    }
  }

  &__alert {
    margin-top: 10px;
  }
}

.prompt {
  max-height: 180px;
  margin: 10px 0 0;
  padding: 10px 12px;
  overflow: auto;
  border-radius: $radius-sm;
  background-color: var(--el-fill-color-light);
  color: var(--el-text-color-regular);
  font-family: $font-mono;
  font-size: 12px;
  line-height: 1.7;
  white-space: pre-wrap;
  word-break: break-word;

  &__bar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }

  &__tabs {
    flex-wrap: nowrap;
  }

  &__links {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
    margin-top: 8px;
    font-size: 12px;
  }

  &__links-label {
    color: var(--el-text-color-secondary);
  }

  &__link {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 3px 8px;
    border-radius: 4px;
    background-color: var(--el-fill-color-light);
    color: var(--el-text-color-regular);
    text-decoration: none;
    transition: background-color 0.2s, color 0.2s;

    &:hover {
      background-color: var(--el-color-primary-light-9);
      color: var(--el-color-primary);
    }
  }

  &__logo {
    width: 16px;
    height: 16px;
    flex: none;
    object-fit: contain;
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

  :deep(.el-input-number) {
    width: 80px;
  }

  :deep(.el-select) {
    width: 100px;
  }

  :deep(.el-radio-group) {
    flex-wrap: nowrap;
  }
}

.preview {
  display: flex;
  flex-direction: column;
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
    align-items: center;
    gap: 10px;
  }

  &__meta {
    color: var(--el-text-color-placeholder);
  }

  &__scroll {
    padding: 24px;
    max-height: calc(100vh - 232px);
    min-height: 380px;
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
      max-height: none;
      padding: 16px;
    }
  }
}

.cell-editor {
  position: fixed;
  z-index: 2000;
  display: flex;
  flex-direction: column;
  gap: 8px;
  box-sizing: border-box;
  width: 288px;
  max-width: calc(100vw - 16px);
  padding: 12px;
  border: 1px solid var(--el-border-color-lighter);
  border-radius: $radius;
  background-color: var(--el-bg-color-overlay);
  box-shadow: var(--el-box-shadow-light);
  color: var(--el-text-color-regular);
  font-size: 12px;

  &__head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    font-weight: 600;
  }

  &__row,
  &__tones {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  &__label {
    flex: none;
    width: 48px;
    color: var(--el-text-color-secondary);
    white-space: nowrap;
  }

  &__hint {
    color: var(--el-text-color-secondary);
  }

  :deep(.el-input) {
    flex: 1;
    min-width: 0;
  }

  &__tone-buttons {
    display: flex;
    flex: 1;
    gap: 4px;

    .el-button {
      flex: 1;
      margin-left: 0;
      padding: 0 2px;
    }
  }
}
</style>

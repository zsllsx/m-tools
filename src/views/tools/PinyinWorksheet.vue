<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { Check, Close, CopyDocument, Delete, Download, MagicStick, Picture, Plus, QuestionFilled, RefreshLeft } from '@element-plus/icons-vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import 'element-plus/theme-chalk/el-message.css'
import 'element-plus/theme-chalk/el-message-box.css'
import { toPng } from 'html-to-image'
import DeepSeekPet from '@/components/DeepSeekPet.vue'
import ImageReferencePanel from '@/components/worksheet/ImageReferencePanel.vue'
import WorksheetPreview from '@/components/worksheet/WorksheetPreview.vue'
import doubaoLogo from '@/assets/ai/logo/doubao.png'
import deepseekLogo from '@/assets/ai/logo/deepseek.svg'
import qwenLogo from '@/assets/ai/logo/qwen-light.png'
import qwenDarkLogo from '@/assets/ai/logo/qwen-dark.png'
import guideImage from '@/assets/guide/pinyin-worksheet-guide.png'
import { useTheme } from '@/composables/useTheme'
import { copyText } from '@/utils/clipboard'
import { downloadDataUrl, timestamp } from '@/utils/download'
import { getPinyinTone, setPinyinTone, toneNumberToMark } from '@/utils/pinyin'
import {
  ANSWER_FONTS,
  DEFAULT_OPTIONS,
  IMAGE_EXTRACT_PROMPTS,
  PAPER_HEIGHT,
  PAPER_WIDTH,
  ROW_ALIGN_OPTIONS,
  ROW_CELL_SIZE_RANGE,
  ROW_FONT_SIZE_RANGE,
  SAMPLE_TEXT,
  normalizeRowSize,
  parseWordInput,
  parseWorksheet
} from '@/utils/worksheet'

/** 图片提取场景常用 AI 快捷入口（logo 取自各站点官方 favicon） */
const DEEPSEEK_CHAT_URL = 'https://chat.deepseek.com/'
const { isDark } = useTheme()
const AI_IMAGE_TOOLS = [
  { name: '豆包', url: 'https://www.doubao.com/chat/', logo: doubaoLogo },
  { name: 'DeepSeek', url: DEEPSEEK_CHAT_URL, logo: deepseekLogo },
  { name: '千问', url: 'https://www.tongyi.com/', logo: qwenLogo, logoDark: qwenDarkLogo }
]

const toolLogo = (item) => (isDark.value && item.logoDark ? item.logoDark : item.logo)

/** DS 开关，默认关闭，本地缓存偏好 */
const PET_STORAGE_KEY = 'm-tools:pinyin-pet-visible'
const showPet = ref(false)
try {
  const savedPet = localStorage.getItem(PET_STORAGE_KEY)
  if (savedPet !== null) showPet.value = savedPet === '1'
} catch {
  // 本地存储不可用时保持默认关闭
}
watch(showPet, (visible) => {
  try {
    localStorage.setItem(PET_STORAGE_KEY, visible ? '1' : '0')
  } catch {
    // 忽略本地存储写入失败
  }
})

/** 快捷录入文本 */
const input = ref(SAMPLE_TEXT)
/** 页面样式配置 */
const options = reactive({ ...DEFAULT_OPTIONS })
/** 最近一次合法结果，输入不合法时保持不变 */
const paper = reactive({ sections: [] })
const errors = ref([])
const exporting = ref(false)
/** 使用说明长图弹窗 */
const guideVisible = ref(false)
/** 是否展开原图对照面板 */
const showReference = ref(false)

/** 原图行选区悬浮对照 */
const referenceBand = ref(null)
const rowFloatRef = ref(null)
const rowFloat = reactive({ visible: false, x: 0, y: 0 })
let rowFloatDrag = null

/** 预览手动调整状态 */
const edited = ref(false)
const selectedGlyph = ref(null)
/** 选中字所属行的生效默认值，单字未覆盖时用于回显开关 */
const selectedDefaults = reactive({ showGrid: true, showPinyin: true, showAnswer: false })
const editorRef = ref(null)
const editor = reactive({ visible: false, left: 0, top: 0 })

const TONES = [
  { value: 1, label: '一声' },
  { value: 2, label: '二声' },
  { value: 3, label: '三声' },
  { value: 4, label: '四声' },
  { value: 0, label: '轻声' }
]

/** 当前编辑字格的声调，用于高亮对应声调按钮 */
const currentTone = computed(() => {
  const glyph = selectedGlyph.value
  if (!glyph || glyph.pinyin === null) return null
  return getPinyinTone(glyph.pinyin)
})

/** 题目总词语数 */
const totalWords = computed(() =>
  paper.sections.reduce((total, section) => total + section.items.length, 0)
)

/** 预览缩放相关 */
const previewRef = ref(null)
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

/** 悬浮参考行按原图宽度比例裁出所选行区域 */
const rowFloatViewStyle = computed(() => {
  const band = referenceBand.value
  if (!band?.imageWidth || !band?.imageHeight) return {}
  const thickness = Math.max(0.001, band.bottom - band.top)
  return {
    aspectRatio: `${band.imageWidth} / ${(thickness * band.imageHeight).toFixed(3)}`
  }
})

const rowFloatImageStyle = computed(() => {
  const band = referenceBand.value
  if (!band) return {}
  const thickness = Math.max(0.001, band.bottom - band.top)
  const brightness = band.brightness ?? 100
  const contrast = band.contrast ?? 100
  return {
    top: `${-(band.top / thickness) * 100}%`,
    filter: `brightness(${brightness}%) contrast(${contrast}%)`
  }
})

function handleBandChange(band) {
  referenceBand.value = band
}

function placeRowFloat() {
  const preview = previewRef.value
  const el = rowFloatRef.value
  if (!preview || !el) return

  const margin = 12
  const barHeight = preview.querySelector('.preview__bar')?.offsetHeight ?? 0
  const maxY = Math.max(margin, preview.clientHeight - el.offsetHeight - margin)

  rowFloat.x = 0
  rowFloat.y = Math.round(Math.max(margin, Math.min(maxY, barHeight + margin)))
}

function openRowFloat() {
  if (!referenceBand.value) return

  const preview = previewRef.value
  if (preview) {
    const margin = 12
    const barHeight = preview.querySelector('.preview__bar')?.offsetHeight ?? 0
    rowFloat.x = 0
    rowFloat.y = Math.round(barHeight + margin)
  }

  rowFloat.visible = true
  nextTick(placeRowFloat)
}

function enableRowFloat() {
  if (!referenceBand.value) return
  if (!rowFloat.visible) {
    openRowFloat()
    return
  }
  nextTick(placeRowFloat)
}

function toggleRowFloat() {
  if (rowFloat.visible) {
    rowFloat.visible = false
    return
  }
  openRowFloat()
}

function startRowFloatDrag(event) {
  if (event.pointerType === 'mouse' && event.button !== 0) return
  if (event.target.closest?.('button')) return

  const preview = previewRef.value
  const el = rowFloatRef.value
  if (!preview || !el) return

  const margin = 8
  rowFloatDrag = {
    startY: event.clientY,
    originY: rowFloat.y,
    minY: margin,
    maxY: Math.max(margin, preview.clientHeight - el.offsetHeight - margin)
  }
  event.currentTarget.setPointerCapture?.(event.pointerId)
  event.preventDefault()
}

function moveRowFloat(event) {
  if (!rowFloatDrag) return
  const y = rowFloatDrag.originY + event.clientY - rowFloatDrag.startY
  rowFloat.x = 0
  rowFloat.y = Math.round(Math.min(Math.max(y, rowFloatDrag.minY), rowFloatDrag.maxY))
}

function stopRowFloatDrag() {
  rowFloatDrag = null
}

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
    if (typeof glyph.showPinyin === 'boolean') return glyph.showPinyin
    return selectedDefaults.showPinyin !== false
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
    if (typeof glyph.showAnswer === 'boolean') return glyph.showAnswer
    return typeof selectedDefaults.showAnswer === 'boolean' ? selectedDefaults.showAnswer : options.showAnswer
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
  get: () => {
    const glyph = selectedGlyph.value
    if (!glyph) return true
    if (typeof glyph.showGrid === 'boolean') return glyph.showGrid
    return selectedDefaults.showGrid !== false
  },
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

function handleTitleUpdate(section, title) {
  if (!section || section.title === title) return
  section.title = title
  markEdited()
  nextTick(measurePaper)
}

let idSeed = 0

function createId(prefix) {
  idSeed += 1
  return `${prefix}-${Date.now().toString(36)}-${idSeed}`
}

/** 清理既无标题也无词语的空题目 */
function pruneEmptySections() {
  for (let index = paper.sections.length - 1; index >= 0; index -= 1) {
    const section = paper.sections[index]
    if (!section.title && !section.items.length) paper.sections.splice(index, 1)
  }
}

function handleDeleteTitle(section) {
  if (!section) return
  const target = paper.sections.find((item) => String(item.id) === String(section.id))
  if (!target || !target.title) return
  target.title = ''
  pruneEmptySections()
  markEdited()
  nextTick(measurePaper)
}

function handleDeleteItem(sectionId, itemId) {
  const section = paper.sections.find((item) => String(item.id) === String(sectionId))
  if (!section) return
  const index = section.items.findIndex((item) => String(item.id) === String(itemId))
  if (index < 0) return

  if (selectedGlyph.value && section.items[index].glyphs.includes(selectedGlyph.value)) closeEditor()

  section.items.splice(index, 1)
  pruneEmptySections()
  markEdited()
  nextTick(measurePaper)
}

function handleRemoveBreak(sectionId, itemId) {
  const section = paper.sections.find((item) => String(item.id) === String(sectionId))
  if (!section) return
  const item = section.items.find((entry) => String(entry.id) === String(itemId))
  if (!item?.breakAfter) return
  item.breakAfter = false
  markEdited()
  nextTick(measurePaper)
}

function handleMoveItem({ sectionId, itemId, targetSectionId, beforeItemId } = {}) {
  if (itemId === null || itemId === undefined || targetSectionId === null || targetSectionId === undefined) return
  if (beforeItemId !== null && beforeItemId !== undefined && String(beforeItemId) === String(itemId)) return

  const source = paper.sections.find((section) => String(section.id) === String(sectionId))
  const target = paper.sections.find((section) => String(section.id) === String(targetSectionId))
  if (!source || !target) return

  const fromIndex = source.items.findIndex((item) => String(item.id) === String(itemId))
  if (fromIndex < 0) return

  if (source === target) {
    const destIndex = beforeItemId !== null && beforeItemId !== undefined
      ? source.items.findIndex((item) => String(item.id) === String(beforeItemId))
      : source.items.length
    if (destIndex < 0) return
    const normalized = destIndex > fromIndex ? destIndex - 1 : destIndex
    if (normalized === fromIndex) return
    const [moved] = source.items.splice(fromIndex, 1)
    source.items.splice(normalized, 0, moved)
  } else {
    const [moved] = source.items.splice(fromIndex, 1)
    const insertIndex = beforeItemId !== null && beforeItemId !== undefined
      ? target.items.findIndex((item) => String(item.id) === String(beforeItemId))
      : -1
    if (insertIndex < 0) target.items.push(moved)
    else target.items.splice(insertIndex, 0, moved)
    pruneEmptySections()
  }

  markEdited()
  nextTick(measurePaper)
}

function handleRowConfigUpdate({ sectionId, rowIndex, patch, glyphs, clearGlyphKey } = {}) {
  const section = paper.sections.find((item) => String(item.id) === String(sectionId))
  if (!section || !patch) return

  if (!Array.isArray(section.rowConfigs)) section.rowConfigs = []
  const current = section.rowConfigs[rowIndex] ?? {}
  const nextCount = patch.count !== undefined ? patch.count : current.count
  const nextAlign = patch.align !== undefined ? patch.align : current.align
  const nextFontSize = patch.fontSize !== undefined ? patch.fontSize : current.fontSize
  const nextCellSize = patch.cellSize !== undefined ? patch.cellSize : current.cellSize
  const nextShowGrid = patch.showGrid !== undefined ? patch.showGrid : current.showGrid
  const nextShowPinyin = patch.showPinyin !== undefined ? patch.showPinyin : current.showPinyin
  const nextShowAnswer = patch.showAnswer !== undefined ? patch.showAnswer : current.showAnswer
  const count = Number(nextCount)
  const normalizeToggle = (value) => (typeof value === 'boolean' ? value : null)
  section.rowConfigs[rowIndex] = {
    count: Number.isInteger(count) && count > 0 ? count : null,
    align: ROW_ALIGN_OPTIONS.some((option) => option.value === nextAlign) ? nextAlign : null,
    fontSize: normalizeRowSize(nextFontSize, ROW_FONT_SIZE_RANGE),
    cellSize: normalizeRowSize(nextCellSize, ROW_CELL_SIZE_RANGE),
    showGrid: normalizeToggle(nextShowGrid),
    showPinyin: normalizeToggle(nextShowPinyin),
    showAnswer: normalizeToggle(nextShowAnswer)
  }

  // 行级开关变更时清除本行单字对应覆盖，让整行每个字都应用新设置
  if (clearGlyphKey && Array.isArray(glyphs)) {
    glyphs.forEach((glyph) => {
      if (glyph && clearGlyphKey in glyph) glyph[clearGlyphKey] = null
    })
  }

  markEdited()
  nextTick(measurePaper)
}

/** 预览中新增标题 / 词语 */
const titleDialogVisible = ref(false)
const titleDraft = ref('')
const wordDialogVisible = ref(false)
const wordDraft = ref('')
const wordSectionId = ref(null)
const wordAfterItemId = ref(null)
const wordAfterRowIndex = ref(null)
const wordAfterRowItemCount = ref(0)
const wordError = ref('')
const worksheetPreviewRef = ref(null)

function openTitleDialog() {
  titleDraft.value = ''
  titleDialogVisible.value = true
}

function onTitleDialogEnter(event) {
  if (event.isComposing) return
  event.preventDefault()
  confirmAddTitle()
}

function confirmAddTitle() {
  const title = String(titleDraft.value ?? '').trim()
  if (!title) {
    ElMessage.warning('请输入标题内容')
    return
  }

  paper.sections.push({ id: createId('section'), title, items: [] })
  titleDialogVisible.value = false
  markEdited()
  nextTick(measurePaper)
}

function sectionLabel(section, index) {
  return `第 ${index + 1} 节 · ${section.title || '（无标题）'}`
}

function openWordDialog(payload) {
  const sectionId = typeof payload === 'object' && payload ? payload.sectionId : payload
  const afterItemId = typeof payload === 'object' && payload ? payload.afterItemId ?? null : null
  const rowIndex = typeof payload === 'object' && payload ? Number(payload.rowIndex) : NaN
  const rowItemCount = typeof payload === 'object' && payload ? Number(payload.rowItemCount) : 0
  wordDraft.value = ''
  wordError.value = ''
  const { sections } = paper
  const exists = sectionId !== null && sectionId !== undefined && sections.some((section) => String(section.id) === String(sectionId))
  const hasRowAnchor =
    exists &&
    afterItemId !== null &&
    afterItemId !== undefined &&
    Number.isInteger(rowIndex) &&
    rowIndex >= 0
  wordSectionId.value = exists ? sectionId : sections[sections.length - 1]?.id ?? null
  wordAfterItemId.value = exists ? afterItemId : null
  wordAfterRowIndex.value = hasRowAnchor ? rowIndex : null
  wordAfterRowItemCount.value = hasRowAnchor && Number.isInteger(rowItemCount) && rowItemCount > 0 ? rowItemCount : 0
  wordDialogVisible.value = true
}

function handleWordSectionChange() {
  wordAfterItemId.value = null
  wordAfterRowIndex.value = null
  wordAfterRowItemCount.value = 0
}

async function confirmAddWord() {
  const { items, errors } = parseWordInput(wordDraft.value)
  if (errors.length) {
    const [first] = errors
    wordError.value = first.line ? `第 ${first.line} 行：${first.message}` : first.message
    return
  }
  if (!items.length) {
    wordError.value = '请输入至少一个词语，词与词之间用空格或换行分隔'
    return
  }

  let section = paper.sections.find((item) => String(item.id) === String(wordSectionId.value))
  if (!section) {
    if (paper.sections.length) {
      wordError.value = '请选择要添加到的题目'
      return
    }
    section = { id: createId('section'), title: '', items: [] }
    paper.sections.push(section)
  }

  const newItems = items.map((item) => ({ ...item, id: createId('item') }))
  const anchorIndex = wordAfterItemId.value !== null && wordAfterItemId.value !== undefined
    ? section.items.findIndex((item) => String(item.id) === String(wordAfterItemId.value))
    : -1
  const targetRowIndex = wordAfterRowIndex.value
  const targetRowItemCount = wordAfterRowItemCount.value
  const shouldPinRow = Number.isInteger(targetRowIndex) && targetRowIndex >= 0 && anchorIndex >= 0

  if (anchorIndex >= 0) section.items.splice(anchorIndex + 1, 0, ...newItems)
  else section.items.push(...newItems)

  wordDialogVisible.value = false
  wordAfterItemId.value = null
  wordAfterRowIndex.value = null
  wordAfterRowItemCount.value = 0
  markEdited()
  nextTick(measurePaper)

  if (!shouldPinRow) return

  await nextTick()
  const addedIds = newItems.map((item) => item.id)
  if (worksheetPreviewRef.value?.rowContainsItems(section.id, targetRowIndex, addedIds)) return

  // 新增词语因行宽或模块数限制被换到下一行时，扩大该行模块数使其留在本行并溢出
  if (!Array.isArray(section.rowConfigs)) section.rowConfigs = []
  const current = section.rowConfigs[targetRowIndex] ?? {}
  const count = Math.max(Number(current.count) || 0, targetRowItemCount + newItems.length)
  section.rowConfigs[targetRowIndex] = { ...current, count }
  markEdited()
  nextTick(measurePaper)
}

function applyTone(tone) {
  const glyph = selectedGlyph.value
  if (!glyph || glyph.pinyin === null || !glyph.pinyin) return
  const next = setPinyinTone(glyph.pinyin, tone)
  if (glyph.pinyin === next) return
  glyph.pinyin = next
  markEdited()
}

/** 编辑浮层优先停留在预览区域内，避免遮住原图对照面板 */
function clampEditorLeft(left, width) {
  const margin = 8
  const bounds = previewRef.value?.getBoundingClientRect()
  const minLeft = bounds ? Math.max(margin, bounds.left + margin) : margin
  const maxLeft = bounds
    ? Math.min(window.innerWidth - width - margin, bounds.right - margin - width)
    : window.innerWidth - width - margin

  return Math.round(Math.max(minLeft, Math.min(left, Math.max(minLeft, maxLeft))))
}

function positionEditor(anchor) {
  const rect = anchor.getBoundingClientRect()
  const margin = 8
  const width = editorRef.value?.offsetWidth ?? 288
  const height = editorRef.value?.offsetHeight ?? 268

  const left = clampEditorLeft(rect.left + rect.width / 2 - width / 2, width)
  let top = rect.bottom + 8
  if (top + height > window.innerHeight - margin) {
    top = Math.max(margin, rect.top - height - 8)
  }

  editor.left = left
  editor.top = Math.round(top)
}

function openEditor(glyph, anchor, defaults) {
  selectedGlyph.value = glyph
  selectedDefaults.showGrid = typeof defaults?.showGrid === 'boolean' ? defaults.showGrid : true
  selectedDefaults.showPinyin = typeof defaults?.showPinyin === 'boolean' ? defaults.showPinyin : true
  selectedDefaults.showAnswer =
    typeof defaults?.showAnswer === 'boolean' ? defaults.showAnswer : options.showAnswer
  editor.visible = true

  const rect = anchor.getBoundingClientRect()
  editor.left = clampEditorLeft(rect.left, editorRef.value?.offsetWidth ?? 288)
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

  // 按实际内边距计算可用宽度，避免响应式下 padding 变化导致纸张被裁切
  const style = window.getComputedStyle(el)
  const paddingX = (parseFloat(style.paddingLeft) || 0) + (parseFloat(style.paddingRight) || 0)
  const available = el.clientWidth - paddingX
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

  // 关闭选中高亮与编辑浮层，并隐藏编辑按钮，避免被截入图片
  closeEditor()
  exporting.value = true
  await nextTick()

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
    nextTick(measurePaper)
  }
}

/** 打开使用说明长图弹窗 */
function openGuide() {
  closeEditor()
  guideVisible.value = true
}

/** 下载使用说明长图 */
function downloadGuide() {
  downloadDataUrl(guideImage, '看拼音写词语-原图重制指南.png')
  ElMessage.success('使用说明图片已开始下载')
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
            <el-button text type="primary" size="small" :icon="QuestionFilled" title="查看使用说明" @click="openGuide">
              使用说明
            </el-button>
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
          class="quick-input"
          type="textarea"
          :autosize="{ minRows: 4, maxRows: 7 }"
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

    <div class="preview-area" :class="{ 'preview-area--with-ref': showReference }">
      <section ref="previewRef" class="preview">
        <div class="preview__bar">
          <div class="preview__title">
            <span>预览</span>
            <span class="preview__tip">点击字格或标题可快捷修改，悬停词语可拖动排序</span>
            <el-tag v-if="edited" size="small" type="warning" effect="plain" round>已手动调整</el-tag>
          </div>
          <div class="preview__bar-right">
            <span class="preview__meta">A4 · {{ scaleText }}</span>
            <span class="preview__pet">
              <span>DS</span>
              <el-switch v-model="showPet" size="small" aria-label="显示 DS" />
            </span>
            <el-button size="small" :icon="Plus" @click="openTitleDialog">新增标题</el-button>
            <el-button size="small" :icon="Plus" @click="openWordDialog()">新增词语</el-button>
            <el-button
              size="small"
              :type="showReference ? 'primary' : ''"
              :plain="showReference"
              :icon="Picture"
              @click="showReference = !showReference"
            >
              {{ showReference ? '收起原图' : '对照原图' }}
            </el-button>
            <el-button type="primary" size="small" :icon="Download" :loading="exporting" @click="exportImage">
              导出图片
            </el-button>
          </div>
        </div>

        <div ref="scrollRef" class="preview__scroll">
          <el-empty
            v-if="!paper.sections.length"
            description="在左侧录入词语，点击「生成预览」后在这里查看练习卷，也可直接新增标题或词语"
          />

          <div v-else class="preview__stage" :style="stageStyle">
            <div ref="scalerRef" class="preview__scaler" :style="{ transform: `scale(${scale})` }">
              <div ref="paperRef">
                <WorksheetPreview
                  ref="worksheetPreviewRef"
                  :sections="paper.sections"
                  :options="options"
                  :selected-glyph="selectedGlyph"
                  :scale="scale"
                  :exporting="exporting"
                  @select-glyph="openEditor"
                  @update-title="handleTitleUpdate"
                  @delete-title="handleDeleteTitle"
                  @delete-item="handleDeleteItem"
                  @add-word="openWordDialog"
                  @move-item="handleMoveItem"
                  @update-row-config="handleRowConfigUpdate"
                  @remove-break="handleRemoveBreak"
                />
              </div>
            </div>
          </div>
        </div>

        <div
          v-if="referenceBand && rowFloat.visible"
          ref="rowFloatRef"
          class="row-float"
          :style="{ left: `${rowFloat.x}px`, top: `${rowFloat.y}px` }"
          @pointerdown="startRowFloatDrag"
          @pointermove="moveRowFloat"
          @pointerup="stopRowFloatDrag"
          @pointercancel="stopRowFloatDrag"
        >
          <div class="row-float__head">
            <span class="row-float__label">参考行 · 拖动移动</span>
            <el-button
              text
              size="small"
              :icon="Close"
              title="关闭悬浮对照"
              aria-label="关闭悬浮对照"
              @click.stop="rowFloat.visible = false"
            />
          </div>
          <div class="row-float__view" :style="rowFloatViewStyle">
            <img
              class="row-float__img"
              :src="referenceBand.url"
              :style="rowFloatImageStyle"
              alt="参考行"
              draggable="false"
            />
          </div>
        </div>
      </section>

      <ImageReferencePanel
        v-show="showReference"
        class="preview-area__ref"
        :active="showReference"
        :floating="rowFloat.visible && !!referenceBand"
        @close="showReference = false"
        @band-change="handleBandChange"
        @toggle-float="toggleRowFloat"
        @request-float="enableRowFloat"
      />
    </div>

    <DeepSeekPet v-if="showPet" :href="DEEPSEEK_CHAT_URL" />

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
              :type="currentTone === tone.value ? 'primary' : ''"
              :plain="currentTone !== tone.value"
              :aria-pressed="currentTone === tone.value"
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

    <el-dialog
      v-model="titleDialogVisible"
      title="新增标题"
      width="min(420px, 92vw)"
      append-to-body
      :close-on-click-modal="false"
    >
      <el-input
        v-model="titleDraft"
        maxlength="80"
        show-word-limit
        placeholder="如：一、看拼音写词语。"
        @keydown.enter="onTitleDialogEnter"
      />
      <p class="dialog-hint">标题会作为新题目追加到预览末尾，可在预览中点击标题修改。</p>
      <template #footer>
        <el-button @click="titleDialogVisible = false">取消</el-button>
        <el-button type="primary" @click="confirmAddTitle">确定</el-button>
      </template>
    </el-dialog>

    <el-dialog
      v-model="wordDialogVisible"
      title="新增词语"
      width="min(480px, 92vw)"
      append-to-body
      :close-on-click-modal="false"
    >
      <div class="word-dialog">
        <div v-if="paper.sections.length" class="word-dialog__row">
          <span class="word-dialog__label">添加到</span>
          <el-select v-model="wordSectionId" placeholder="选择题目" @change="handleWordSectionChange">
            <el-option
              v-for="(section, index) in paper.sections"
              :key="section.id"
              :label="sectionLabel(section, index)"
              :value="section.id"
            />
          </el-select>
        </div>
        <p v-else class="dialog-hint">当前没有题目，确定后将自动新建题目并加入这些词语。</p>
        <p v-if="wordAfterItemId !== null" class="dialog-hint">从行配置打开：新增的词语会追加到该行末尾，放不下时不自动换行，随该行溢出。</p>

        <div class="word-dialog__row word-dialog__row--top">
          <span class="word-dialog__label">词语</span>
          <el-input
            v-model="wordDraft"
            type="textarea"
            :rows="4"
            resize="none"
            placeholder="如：春天 柳树 绿色(lv4 se4)&#10;用空格或换行分隔多个词语，自动注音"
            @keydown.ctrl.enter.prevent="confirmAddWord"
          />
        </div>

        <p class="dialog-hint">
          支持 <code>绿色(lv4 se4)</code> 自定义拼音、<code>(chun1 tian1)</code> 仅拼音条目，以及用
          <code>\n</code> 指定换行。
        </p>
        <el-alert v-if="wordError" :title="wordError" type="warning" :closable="false" show-icon />
      </div>
      <template #footer>
        <el-button @click="wordDialogVisible = false">取消</el-button>
        <el-button type="primary" @click="confirmAddWord">确定</el-button>
      </template>
    </el-dialog>

    <el-dialog
      v-model="guideVisible"
      title="使用说明 · 原图重制指南"
      width="min(1000px, 94vw)"
      top="4vh"
      append-to-body
      class="guide-dialog"
    >
      <div class="guide-dialog__body">
        <p class="guide-dialog__hint">
          从用户原图到重制成品，4 步完成。长图内容较多，可在下方滚动查看；点击「下载图片」保存高清原图到本地。
        </p>
        <div class="guide-dialog__scroll">
          <img
            class="guide-dialog__img"
            :src="guideImage"
            alt="看拼音写词语 · 原图重制使用说明长图"
            draggable="false"
          />
        </div>
      </div>
      <template #footer>
        <el-button @click="guideVisible = false">关闭</el-button>
        <el-button type="primary" :icon="Download" @click="downloadGuide">下载图片</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped lang="scss">
.worksheet {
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
  // 滚动条贴边，避免内容被挤压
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
    margin-bottom: 10px;
  }

  &__title {
    flex-shrink: 0;
    font-size: 14px;
    font-weight: 600;
    white-space: nowrap;
  }

  &__tools {
    display: flex;
    flex: 1;
    flex-wrap: wrap;
    align-items: center;
    justify-content: flex-end;
    gap: 2px;
    min-width: 0;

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

.preview-area {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  grid-template-rows: minmax(0, 1fr);
  gap: 16px;
  min-height: 0;
  align-items: stretch;

  &--with-ref {
    grid-template-columns: minmax(0, 1fr) 320px;
  }

  @media (max-width: 1024px) {
    &--with-ref {
      grid-template-columns: minmax(0, 1fr);

      .preview-area__ref {
        order: -1;
      }
    }
  }

  @include tablet {
    grid-template-rows: auto;
    gap: 12px;
  }
}

.preview-area__ref {
  min-height: 0;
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

  &__pet {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    color: var(--el-text-color-regular);
    font-size: 12px;
    line-height: 1;
    white-space: nowrap;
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

.row-float {
  position: absolute;
  z-index: 6;
  box-sizing: border-box;
  width: 100%;
  overflow: hidden;
  border: 1px solid var(--el-border-color);
  border-radius: $radius-sm;
  background-color: var(--el-bg-color-overlay);
  box-shadow: 0 6px 20px rgba(0, 0, 0, 0.18);
  cursor: move;
  touch-action: none;
  user-select: none;

  &__head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    padding: 2px 4px 2px 10px;
    border-bottom: 1px solid var(--el-border-color-lighter);
    color: var(--el-text-color-secondary);
    font-size: 11px;
    line-height: 1.6;
  }

  &__label {
    white-space: nowrap;
  }

  &__view {
    position: relative;
    width: 100%;
    overflow: hidden;
    background-color: #fff;
  }

  &__img {
    position: absolute;
    left: 0;
    display: block;
    width: 100%;
    max-width: none;
    height: auto;
    pointer-events: none;
    user-select: none;
  }
}

.dialog-hint {
  margin: 10px 0 0;
  color: var(--el-text-color-secondary);
  font-size: 12px;
  line-height: 1.7;

  code {
    padding: 1px 4px;
    border-radius: 4px;
    background-color: var(--el-fill-color-light);
    color: var(--el-color-primary);
    font-family: $font-mono;
    font-size: 11px;
  }
}

.word-dialog {
  display: flex;
  flex-direction: column;
  gap: 10px;

  &__row {
    display: flex;
    align-items: center;
    gap: 8px;

    &--top {
      align-items: flex-start;
    }

    :deep(.el-select) {
      flex: 1;
      min-width: 0;
    }

    :deep(.el-textarea) {
      flex: 1;
      min-width: 0;
    }
  }

  &__label {
    flex: none;
    width: 48px;
    color: var(--el-text-color-regular);
    font-size: 12px;
    white-space: nowrap;
  }

  .dialog-hint {
    margin: 0;
  }
}

.guide-dialog {
  &__body {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }

  &__hint {
    margin: 0;
    color: var(--el-text-color-secondary);
    font-size: 13px;
    line-height: 1.65;
  }

  &__scroll {
    min-height: 220px;
    max-height: calc(86vh - 200px);
    overflow: auto;
    overscroll-behavior: contain;
    border: 1px solid var(--el-border-color-lighter);
    border-radius: $radius-sm;
    background-color: #f4f7fd;
  }

  &__img {
    display: block;
    width: 100%;
    height: auto;
    user-select: none;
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

/* ---------------- 笔记本缩放（125% / 150%）适配 ----------------
 * 125%/150% 系统缩放下，常见 1920/1366 屏幕可用 CSS 宽度约为 1536/1280/1093/1024px。
 * 策略：优先压缩两侧栏宽度，把 3 栏（录入 / 预览 / 原图）保持到 1025px；
 * 更窄时再上下堆叠，并把右侧区域改为可纵向滚动，避免原图面板被裁切。
 */
@media (min-width: 901px) and (max-width: 1440px) {
  .worksheet {
    grid-template-columns: 340px minmax(0, 1fr);
    gap: 14px;
    padding: 16px 20px;
  }

  .preview-area {
    gap: 12px;

    &--with-ref {
      grid-template-columns: minmax(0, 1fr) 292px;
    }
  }
}

@media (min-width: 901px) and (max-width: 1280px) {
  .worksheet {
    grid-template-columns: 324px minmax(0, 1fr);
    gap: 12px;
    padding: 16px;
  }

  .card {
    padding: 14px;

    &__tools :deep(.el-button) {
      padding-right: 5px;
      padding-left: 5px;
    }
  }

  .fields {
    gap: 6px 8px;
  }

  .field {
    gap: 4px;

    &__label {
      width: 44px;
    }

    :deep(.el-input-number) {
      width: 70px;
    }

    :deep(.el-select) {
      flex: 1;
      width: auto;
      min-width: 0;
    }

    :deep(.el-radio-button__inner) {
      padding: 5px 7px;
    }
  }

  .preview-area--with-ref {
    grid-template-columns: minmax(0, 1fr) 264px;
  }

  .preview__scroll {
    padding: 16px;
  }

  .preview__tip {
    display: none;
  }
}

@media (min-width: 901px) and (max-width: 1160px) {
  .worksheet {
    grid-template-columns: 304px minmax(0, 1fr);
  }

  .card {
    padding: 12px;
  }

  .field {
    &__label {
      width: 40px;
      font-size: 11px;
    }

    :deep(.el-input-number) {
      width: 64px;
    }
  }

  .preview-area--with-ref {
    grid-template-columns: minmax(0, 1fr) 236px;
  }
}

/* 1024px 及以下三栏过窄，原图面板改为上下堆叠并由右侧区域整体滚动 */
@media (min-width: 901px) and (max-width: 1024px) {
  .preview-area {
    display: flex;
    flex-direction: column;
    gap: 12px;
    overflow-y: auto;

    .preview {
      flex: 1 0 auto;
      min-height: 420px;
    }

    &--with-ref {
      .preview {
        flex: 0 0 auto;
        height: clamp(420px, 58vh, 640px);
      }

      .preview-area__ref {
        flex: 0 0 auto;
        order: -1;
        height: clamp(360px, 44vh, 480px);
      }
    }
  }
}
</style>

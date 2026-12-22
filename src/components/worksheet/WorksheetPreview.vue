<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { Close, Delete, Plus, Rank, Setting } from '@element-plus/icons-vue'
// 拼音识字字体：a / g 为单层写法，声调字符覆盖完整
import '@fontsource/andika/400.css'
import {
  PAPER_HEIGHT,
  PAPER_WIDTH,
  PINYIN_FONT,
  ROW_ALIGN_OPTIONS,
  ROW_CELL_SIZE_RANGE,
  ROW_FONT_SIZE_RANGE,
  getAnswerFontFamily,
  normalizeRowSize
} from '@/utils/worksheet'

const props = defineProps({
  sections: {
    type: Array,
    default: () => []
  },
  options: {
    type: Object,
    required: true
  },
  selectedGlyph: {
    type: Object,
    default: null
  },
  /** 预览缩放比例，用于让悬浮操作按钮保持屏幕上的真实尺寸 */
  scale: {
    type: Number,
    default: 1
  },
  /** 导出图片时隐藏所有编辑按钮，避免被截入图片 */
  exporting: {
    type: Boolean,
    default: false
  }
})

const emit = defineEmits([
  'select-glyph',
  'update-title',
  'delete-title',
  'add-word',
  'delete-item',
  'move-item',
  'update-row-config',
  'remove-break'
])

const ROW_ALIGN_VALUES = ROW_ALIGN_OPTIONS.map((option) => option.value)
const ROW_COUNT_RANGE = { min: 1, max: 20 }

function selectGlyph(glyph, event, row) {
  event.stopPropagation()
  emit('select-glyph', glyph, event.currentTarget, rowGlyphDefaults(row))
}

/** 当前行的生效默认值，供单字编辑浮层在单字未覆盖时回显 */
function rowGlyphDefaults(row) {
  return {
    showGrid: typeof row.showGrid === 'boolean' ? row.showGrid : true,
    showPinyin: typeof row.showPinyin === 'boolean' ? row.showPinyin : true,
    showAnswer: typeof row.showAnswer === 'boolean' ? row.showAnswer : props.options.showAnswer
  }
}

/** 预览中直接编辑标题 */
const editingTitleId = ref(null)
const titleDraft = ref('')
const titleInputRef = ref(null)

function startTitleEdit(section) {
  editingTitleId.value = section.id
  titleDraft.value = section.title
  nextTick(() => {
    const input = Array.isArray(titleInputRef.value) ? titleInputRef.value[0] : titleInputRef.value
    input?.focus()
    input?.select()
  })
}

function commitTitle(section) {
  if (editingTitleId.value !== section.id) return
  const next = String(titleDraft.value ?? '').trim()
  editingTitleId.value = null
  if (!next || next === section.title) return
  emit('update-title', section.source, next)
}

function cancelTitle() {
  editingTitleId.value = null
}

function onTitleEnter(section, event) {
  if (event.isComposing) return
  event.preventDefault()
  commitTitle(section)
}

function onTitleEscape(event) {
  if (event.isComposing) return
  event.preventDefault()
  event.stopPropagation()
  cancelTitle()
}

watch(
  () => props.sections,
  (sections) => {
    if (editingTitleId.value === null) return
    if (!sections.some((section) => section.id === editingTitleId.value)) cancelTitle()
  }
)

/** 版心宽度（页面宽度去掉左右内边距） */
const contentWidth = computed(() => PAPER_WIDTH - props.options.padding * 2)

/** 单列宽度 */
const columnWidth = computed(() => {
  const { columns, columnGap } = props.options
  const gaps = Math.max(0, columns - 1) * columnGap
  return Math.max(1, (contentWidth.value - gaps) / columns)
})

/** 同一词语内的田字格是否无缝相连 */
const cellGap = computed(() => (props.options.joinCells ? 0 : props.options.cellGap))

const paperStyle = computed(() => ({
  width: `${PAPER_WIDTH}px`,
  minHeight: `${PAPER_HEIGHT}px`,
  padding: `${props.options.padding}px`,
  backgroundColor: props.options.background,
  color: props.options.color
}))

const titleStyle = computed(() => ({
  fontSize: `${Math.round(props.options.fontSize * 1.35)}px`,
  fontFamily: getAnswerFontFamily(props.options.answerFont),
  textAlign: props.options.align,
  marginBottom: `${Math.round(props.options.fontSize * 1.1)}px`
}))

const alignFlex = computed(() =>
  props.options.align === 'center' ? 'center' : props.options.align === 'right' ? 'flex-end' : 'flex-start'
)

const itemStyle = computed(() => ({ justifyContent: alignFlex.value }))

/** 行内拼音样式（字号可由行配置单独覆盖） */
function pinyinRowStyle(row) {
  return {
    display: 'flex',
    gap: `${cellGap.value}px`,
    fontFamily: PINYIN_FONT,
    fontSize: `${row.effectiveFontSize}px`,
    lineHeight: 1.25
  }
}

function syllableStyle(row) {
  return {
    flex: 'none',
    width: `${row.effectiveCellSize}px`,
    textAlign: 'center',
    whiteSpace: 'nowrap'
  }
}

function cellsStyle(row) {
  return {
    display: 'flex',
    gap: `${cellGap.value}px`,
    marginTop: `${Math.max(2, Math.round(row.effectiveFontSize * 0.3))}px`
  }
}

function cellStyle(row) {
  return {
    width: `${row.effectiveCellSize}px`,
    height: `${row.effectiveCellSize}px`
  }
}

function charStyle(row) {
  return {
    fontFamily: getAnswerFontFamily(props.options.answerFont),
    fontSize: `${Math.round(row.effectiveCellSize * 0.62)}px`,
    lineHeight: 1
  }
}

/** 一行最多能放多少个田字格（按指定田字格尺寸计算） */
function lineCapacityOf(cellSize) {
  return Math.max(1, Math.floor((contentWidth.value + cellGap.value) / (cellSize + cellGap.value)))
}

/** 指定格子数时的实际宽度 */
function widthOf(count, cellSize = props.options.cellSize) {
  return count * cellSize + (count - 1) * cellGap.value
}

/** 该宽度需要占用多少列 */
function spanOf(count, cellSize = props.options.cellSize) {
  const { columns, columnGap } = props.options
  const span = Math.ceil((widthOf(count, cellSize) + columnGap) / (columnWidth.value + columnGap))
  return Math.max(1, Math.min(columns, span))
}

/** 占位槽宽度，与网格列一一对应，保证各行左右对齐 */
function slotOf(span) {
  const { columnGap } = props.options
  return span * columnWidth.value + (span - 1) * columnGap
}

/** 句子过长时按行拆分，保证不会超出页面宽度 */
function splitLines(glyphs, capacity) {
  if (glyphs.length <= capacity) return [glyphs]

  const lines = []
  for (let index = 0; index < glyphs.length; index += capacity) {
    lines.push(glyphs.slice(index, index + capacity))
  }
  return lines
}

function normalizeRowCount(value) {
  const count = Number(value)
  return Number.isInteger(count) && count > 0 ? count : null
}

function normalizeRowAlign(value) {
  return ROW_ALIGN_VALUES.includes(value) ? value : null
}

function normalizeRowToggle(value) {
  return typeof value === 'boolean' ? value : null
}

function normalizeRowConfig(config) {
  return {
    count: normalizeRowCount(config?.count),
    align: normalizeRowAlign(config?.align),
    fontSize: normalizeRowSize(config?.fontSize, ROW_FONT_SIZE_RANGE),
    cellSize: normalizeRowSize(config?.cellSize, ROW_CELL_SIZE_RANGE),
    showGrid: normalizeRowToggle(config?.showGrid),
    showPinyin: normalizeRowToggle(config?.showPinyin),
    showAnswer: normalizeRowToggle(config?.showAnswer)
  }
}

function measureItem(item, cellSize, singleLine = false) {
  const chunks = singleLine ? [item.glyphs] : splitLines(item.glyphs, lineCapacityOf(cellSize))
  const span = chunks.length > 1 ? props.options.columns : spanOf(item.glyphs.length, cellSize)
  return { chunks, span }
}

function buildRowItem(item, geometry, cellSize) {
  const lines = geometry.chunks.map((glyphs, index) => ({
    key: `${item.id}-${index}`,
    glyphs,
    width: widthOf(glyphs.length, cellSize),
    marginTop: index === 0 ? 0 : Math.round(props.options.rowGap * 0.5)
  }))

  return {
    id: item.id,
    word: item.word,
    breakAfter: item.breakAfter,
    span: geometry.span,
    slot: slotOf(geometry.span),
    width: Math.max(...lines.map((line) => line.width)),
    lines
  }
}

/** 按当前配置把题目排成若干行，支持每行单独设置模块数、对齐、字号与田字格大小 */
function groupRows(items, rowConfigs = []) {
  const columns = props.options.columns
  const rows = []
  let current = []
  let used = 0

  const configAt = (index) => normalizeRowConfig(Array.isArray(rowConfigs) ? rowConfigs[index] : null)

  const rowMetrics = (index) => {
    const config = configAt(index)
    return {
      config,
      cellSize: config.cellSize ?? props.options.cellSize,
      fontSize: config.fontSize ?? props.options.fontSize
    }
  }

  const flush = () => {
    if (!current.length) return
    const index = rows.length
    const { config, cellSize, fontSize } = rowMetrics(index)
    const rowItems = current.map(({ item, geometry }) => buildRowItem(item, geometry, cellSize))
    const spread = config.align === 'justify' || config.align === 'distribute'
    const gap = spread ? 0 : props.options.columnGap
    const slotTotal = rowItems.reduce((sum, item) => sum + item.slot, 0) + gap * Math.max(0, rowItems.length - 1)
    // 对齐方式或超出网格宽度时按实际宽度排布，保证溢出的模块不会被下一个模块覆盖
    const naturalWidth =
      Boolean(config.align) ||
      slotTotal > contentWidth.value + 0.5 ||
      rowItems.some((item) => item.width > item.slot + 0.5)
    rows.push({
      index,
      items: rowItems,
      count: config.count,
      align: config.align,
      fontSize: config.fontSize,
      cellSize: config.cellSize,
      showGrid: config.showGrid,
      showPinyin: config.showPinyin,
      showAnswer: config.showAnswer,
      effectiveFontSize: fontSize,
      effectiveCellSize: cellSize,
      naturalWidth
    })
    current = []
    used = 0
  }

  items.forEach((item) => {
    if (current.length) {
      const { config, cellSize } = rowMetrics(rows.length)
      if (config.count !== null) {
        // 设置了模块数：只按数量分行，不因行宽自动换行
        if (current.length >= config.count) flush()
      } else {
        const geometry = measureItem(item, cellSize)
        if (geometry.span >= columns || used + geometry.span > columns) flush()
      }
    }

    const { config, cellSize } = rowMetrics(rows.length)
    const countMode = config.count !== null
    const geometry = measureItem(item, cellSize, countMode)

    if (!countMode && geometry.span >= columns) {
      current = [{ item, geometry }]
      used = columns
      flush()
      return
    }

    current.push({ item, geometry })
    used += geometry.span

    if (item.breakAfter || (!countMode && used >= columns) || (countMode && current.length >= config.count)) {
      flush()
    }
  })

  flush()

  return rows
}

const renderedSections = computed(() =>
  props.sections.map((section) => {
    const items = section.items.map((item) => ({
      id: item.id,
      word: item.word || item.glyphs.map((glyph) => glyph.pinyin || glyph.char).join(''),
      glyphs: item.glyphs,
      breakAfter: Boolean(item.breakAfter)
    }))

    return {
      id: section.id,
      title: section.title,
      source: section,
      items: section.items,
      itemIds: section.items.map((item) => item.id),
      rows: groupRows(items, section.rowConfigs)
    }
  })
)

const sectionStyles = computed(() =>
  renderedSections.value.map((section, index) => {
    const isLast = index === renderedSections.value.length - 1
    return { marginBottom: isLast ? '0px' : `${Math.round(props.options.rowGap * 0.8)}px` }
  })
)

const ROW_JUSTIFY = {
  left: 'flex-start',
  right: 'flex-end',
  center: 'center',
  justify: 'space-between',
  distribute: 'space-evenly'
}

function isSpreadRow(row) {
  return row.align === 'justify' || row.align === 'distribute'
}

function rowStyle(row) {
  const spread = isSpreadRow(row)
  return {
    position: 'relative',
    display: 'flex',
    alignItems: 'flex-start',
    justifyContent: row.align ? ROW_JUSTIFY[row.align] : 'flex-start',
    gap: spread ? '0px' : `${props.options.columnGap}px`,
    marginTop: row.index === 0 ? '0px' : `${props.options.rowGap}px`
  }
}

function itemRowStyle(row) {
  return { justifyContent: row.align ? 'flex-start' : alignFlex.value }
}

function itemBoxStyle(row, item) {
  return { width: `${row.naturalWidth ? item.width : item.slot}px` }
}

function lineAlign(row) {
  if (row.align === 'left') return 'flex-start'
  if (row.align === 'right') return 'flex-end'
  if (row.align === 'center') return 'center'
  return alignFlex.value
}

const lineStyle = (line, row) => ({
  display: 'flex',
  flexDirection: 'column',
  alignItems: lineAlign(row),
  marginTop: `${line.marginTop}px`
})

/** 标点与数字始终显示；汉字优先用单格设置，其次行设置，最后跟随全局「显示答案」 */
function shouldShowChar(glyph, row) {
  if (!glyph.hanzi) return true
  if (typeof glyph.showAnswer === 'boolean') return glyph.showAnswer
  if (typeof row.showAnswer === 'boolean') return row.showAnswer
  return props.options.showAnswer
}

function shouldShowPinyin(glyph, row) {
  if (typeof glyph.showPinyin === 'boolean') return glyph.showPinyin
  if (typeof row.showPinyin === 'boolean') return row.showPinyin
  return true
}

function shouldShowGrid(glyph, row) {
  if (typeof glyph.showGrid === 'boolean') return glyph.showGrid
  if (typeof row.showGrid === 'boolean') return row.showGrid
  return true
}

/** 操作层反向缩放，预览缩放时按钮仍保持屏幕上的真实尺寸 */
const uiScale = computed(() => (props.scale > 0 ? 1 / props.scale : 1))
const itemActionsStyle = computed(() => ({
  transform: `translateX(-50%) scale(${uiScale.value})`,
  transformOrigin: 'top center'
}))
const titleActionsStyle = computed(() => ({
  transform: `scale(${uiScale.value})`,
  transformOrigin: 'left center'
}))
const rowTriggerStyle = computed(() => ({
  transform: `scale(${uiScale.value})`,
  transformOrigin: 'top right'
}))

/** 每行左侧的行配置：显示模块数、对齐方式与添加词语 */
const openRowKey = ref(null)

function rowKey(section, row) {
  return `${section.id}-${row.index}`
}

function rowHasConfig(row) {
  return (
    row.count !== null ||
    Boolean(row.align) ||
    row.fontSize !== null ||
    row.cellSize !== null ||
    row.showGrid !== null ||
    row.showPinyin !== null ||
    row.showAnswer !== null
  )
}

function effectiveRowAlign(row) {
  return row.align || props.options.align
}

function updateRowConfig(section, row, patch, glyphs = null, clearGlyphKey = null) {
  emit('update-row-config', {
    sectionId: section.id,
    rowIndex: row.index,
    patch,
    glyphs,
    clearGlyphKey
  })
}

function changeRowCount(section, row, value) {
  updateRowConfig(section, row, { count: normalizeRowCount(value) })
}

function changeRowAlign(section, row, value) {
  updateRowConfig(section, row, { align: normalizeRowAlign(value) })
}

function changeRowFontSize(section, row, value) {
  updateRowConfig(section, row, { fontSize: normalizeRowSize(value, ROW_FONT_SIZE_RANGE) })
}

function changeRowCellSize(section, row, value) {
  updateRowConfig(section, row, { cellSize: normalizeRowSize(value, ROW_CELL_SIZE_RANGE) })
}

/** 行级开关：写入行配置并清掉该行单字的同项覆盖，使整行重新跟随行设置 */
function updateRowToggle(section, row, key, value) {
  const glyphs = row.items.flatMap((item) => item.lines.flatMap((line) => line.glyphs))
  updateRowConfig(section, row, { [key]: normalizeRowToggle(value) }, glyphs, key)
}

function changeRowShowGrid(section, row, value) {
  updateRowToggle(section, row, 'showGrid', value)
}

function changeRowShowPinyin(section, row, value) {
  updateRowToggle(section, row, 'showPinyin', value)
}

function changeRowShowAnswer(section, row, value) {
  updateRowToggle(section, row, 'showAnswer', value)
}

/** 未设置（留空为自动）时点击 +/-，从当前生效值开始步进，而不是从最小/最大值开始 */
function stepRowValueFromAuto(event, isAuto, current, range, apply) {
  if (!isAuto || event.button !== 0) return
  const target = event.target?.closest?.('.el-input-number__increase, .el-input-number__decrease')
  if (!target) return
  event.preventDefault()
  event.stopPropagation()
  const offset = target.classList.contains('el-input-number__increase') ? 1 : -1
  const next = Math.min(range.max, Math.max(range.min, current + offset))
  if (next !== current) apply(next)
}

function addWordAfterRow(section, row) {
  const lastItem = row.items[row.items.length - 1]
  emit('add-word', {
    sectionId: section.id,
    afterItemId: lastItem?.id ?? null,
    rowIndex: row.index,
    rowItemCount: row.items.length
  })
}

/** 供父组件核对新增词语是否仍在目标行内（未被自动换行挤走） */
function rowContainsItems(sectionId, rowIndex, itemIds = []) {
  const section = renderedSections.value.find((item) => sameId(item.id, sectionId))
  const row = section?.rows?.find((item) => item.index === Number(rowIndex))
  if (!row) return false
  const ids = new Set(row.items.map((item) => String(item.id)))
  return itemIds.every((id) => ids.has(String(id)))
}

defineExpose({ rowContainsItems })

function handleRowPopperShow(section, row) {
  openRowKey.value = rowKey(section, row)
}

function handleRowPopperHide(section, row) {
  if (openRowKey.value === rowKey(section, row)) openRowKey.value = null
}

/** 指针拖拽排序：支持同题目内及跨题目移动词语 */
const dragState = ref(null)
const dropTarget = ref(null)

function sameId(a, b) {
  return a !== null && a !== undefined && b !== null && b !== undefined && String(a) === String(b)
}

function isDraggingItem(itemId) {
  return Boolean(dragState.value && sameId(dragState.value.itemId, itemId))
}

function isSectionDrop(sectionId) {
  const target = dropTarget.value
  return Boolean(target && sameId(target.sectionId, sectionId) && !target.itemId)
}

function dropClass(sectionId, itemId) {
  const target = dropTarget.value
  if (!target || !sameId(target.sectionId, sectionId) || !sameId(target.itemId, itemId)) return ''
  return target.position === 'before' ? 'item--drop-before' : 'item--drop-after'
}

function startDrag(sectionId, itemId, event) {
  if (event.pointerType === 'mouse' && event.button !== 0) return
  event.preventDefault()
  event.stopPropagation()

  const itemEl = event.currentTarget?.closest?.('.item')
  const rect = itemEl?.getBoundingClientRect()
  dragState.value = {
    sectionId,
    itemId,
    startX: event.clientX,
    startY: event.clientY,
    moved: false,
    sourceRect: rect
      ? { left: rect.left, top: rect.top, right: rect.right, bottom: rect.bottom }
      : null
  }
  dropTarget.value = null
  document.body.classList.add('is-dragging-word')
  window.addEventListener('pointermove', onDragMove, { passive: false })
  window.addEventListener('pointerup', onDragEnd)
  window.addEventListener('pointercancel', onDragCancel)
  window.addEventListener('keydown', onDragKeydown)
}

function onDragMove(event) {
  const state = dragState.value
  if (!state) return

  if (!state.moved) {
    if (Math.hypot(event.clientX - state.startX, event.clientY - state.startY) < 5) return
    state.moved = true
  }

  event.preventDefault()

  // 仍停留在被拖动词语自身区域内时不产生落点，避免轻微拖动被误判为移到末尾
  const rect = state.sourceRect
  if (
    rect &&
    event.clientX >= rect.left &&
    event.clientX <= rect.right &&
    event.clientY >= rect.top &&
    event.clientY <= rect.bottom
  ) {
    dropTarget.value = null
    return
  }

  const el = document.elementFromPoint(event.clientX, event.clientY)
  if (!el) {
    dropTarget.value = null
    return
  }

  const itemEl = el.closest('[data-word-id]')
  if (itemEl) {
    const targetItemId = itemEl.dataset.wordId
    if (sameId(targetItemId, state.itemId)) {
      dropTarget.value = null
      return
    }

    const bodyEl = itemEl.querySelector('.item__body') ?? itemEl
    const rect = bodyEl.getBoundingClientRect()
    const position = event.clientX < rect.left + rect.width / 2 ? 'before' : 'after'
    dropTarget.value = {
      sectionId: itemEl.dataset.sectionId,
      itemId: targetItemId,
      position
    }
    return
  }

  const sectionEl = el.closest('[data-section-id]')
  if (sectionEl) {
    dropTarget.value = {
      sectionId: sectionEl.dataset.sectionId,
      itemId: null,
      position: 'end'
    }
    return
  }

  dropTarget.value = null
}

function finishDrag(apply) {
  const state = dragState.value
  const target = dropTarget.value
  cleanupDrag()

  if (!apply || !state?.moved || !target) return

  const section = renderedSections.value.find((item) => sameId(item.id, target.sectionId))
  if (!section) return

  let beforeItemId = null
  if (target.itemId) {
    if (target.position === 'before') {
      beforeItemId = target.itemId
    } else {
      const index = section.itemIds.findIndex((id) => sameId(id, target.itemId))
      beforeItemId = index >= 0 ? section.itemIds[index + 1] ?? null : null
    }
  }

  emit('move-item', {
    sectionId: state.sectionId,
    itemId: state.itemId,
    targetSectionId: target.sectionId,
    beforeItemId
  })
}

function cleanupDrag() {
  window.removeEventListener('pointermove', onDragMove)
  window.removeEventListener('pointerup', onDragEnd)
  window.removeEventListener('pointercancel', onDragCancel)
  window.removeEventListener('keydown', onDragKeydown)
  document.body.classList.remove('is-dragging-word')
  dragState.value = null
  dropTarget.value = null
}

function onDragEnd() {
  finishDrag(true)
}

function onDragCancel() {
  finishDrag(false)
}

function onDragKeydown(event) {
  if (event.key !== 'Escape') return
  event.preventDefault()
  finishDrag(false)
}

onBeforeUnmount(cleanupDrag)
</script>

<template>
  <div class="paper" :style="paperStyle">
    <section
      v-for="(section, sectionIndex) in renderedSections"
      :key="section.id"
      class="paper__section"
      :class="{ 'paper__section--drop': isSectionDrop(section.id) }"
      :style="sectionStyles[sectionIndex]"
      :data-section-id="section.id"
    >
      <div v-if="section.title || editingTitleId === section.id" class="paper__head">
        <input
          v-if="editingTitleId === section.id"
          ref="titleInputRef"
          v-model="titleDraft"
          class="paper__title paper__title-input"
          :style="titleStyle"
          type="text"
          aria-label="修改标题"
          spellcheck="false"
          @keydown.enter="onTitleEnter(section, $event)"
          @keydown.esc="onTitleEscape"
          @blur="commitTitle(section)"
        />
        <h1
          v-else
          class="paper__title"
          :style="titleStyle"
          title="点击修改标题"
          @click="startTitleEdit(section)"
        >
          <span class="paper__title-text">
            {{ section.title }}
            <span v-if="!exporting" class="paper__title-actions" :style="titleActionsStyle">
              <button
                type="button"
                class="paper__title-del"
                title="删除标题"
                aria-label="删除标题"
                @click.stop="emit('delete-title', section.source)"
              >
                <Close />
              </button>
            </span>
          </span>
        </h1>
      </div>

      <div v-if="section.rows.length" class="paper__rows">
        <div v-for="row in section.rows" :key="row.index" :style="rowStyle(row)">
          <el-popover
            v-if="!exporting"
            placement="right-start"
            trigger="click"
            :width="316"
            :show-arrow="false"
            :offset="8"
            @before-enter="handleRowPopperShow(section, row)"
            @after-leave="handleRowPopperHide(section, row)"
          >
            <template #reference>
              <button
                type="button"
                class="row-config-trigger"
                :class="{
                  'row-config-trigger--open': openRowKey === rowKey(section, row),
                  'row-config-trigger--active': rowHasConfig(row)
                }"
                :style="rowTriggerStyle"
                :title="`第 ${row.index + 1} 行配置`"
                :aria-label="`打开第 ${row.index + 1} 行配置`"
              >
                <Setting />
              </button>
            </template>

            <div class="row-config">
              <div class="row-config__head">
                <span class="row-config__title">第 {{ row.index + 1 }} 行</span>
                <span class="row-config__count">{{ row.items.length }} 个模块</span>
                <span v-if="rowHasConfig(row)" class="row-config__badge">已设置</span>
              </div>
              <div class="row-config__words">
                {{ row.items.map((item) => item.word).filter(Boolean).join(' / ') || '（仅拼音）' }}
              </div>

              <div class="row-config__field">
                <span class="row-config__label">显示模块</span>
                <el-input-number
                  :model-value="row.count"
                  :min="ROW_COUNT_RANGE.min"
                  :max="ROW_COUNT_RANGE.max"
                  :precision="0"
                  :value-on-clear="null"
                  size="small"
                  controls-position="right"
                  placeholder="自动"
                  @mousedown.capture="
                    (event) =>
                      stepRowValueFromAuto(event, row.count === null, row.items.length, ROW_COUNT_RANGE, (value) =>
                        changeRowCount(section, row, value)
                      )
                  "
                  @update:model-value="(value) => changeRowCount(section, row, value)"
                />
                <span class="row-config__unit">个</span>
                <el-button
                  v-if="row.count !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowCount(section, row, null)"
                >
                  自动
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">字体大小</span>
                <el-input-number
                  :model-value="row.fontSize"
                  :min="ROW_FONT_SIZE_RANGE.min"
                  :max="ROW_FONT_SIZE_RANGE.max"
                  :step="1"
                  :value-on-clear="null"
                  size="small"
                  controls-position="right"
                  placeholder="自动"
                  @mousedown.capture="
                    (event) =>
                      stepRowValueFromAuto(
                        event,
                        row.fontSize === null,
                        row.effectiveFontSize,
                        ROW_FONT_SIZE_RANGE,
                        (value) => changeRowFontSize(section, row, value)
                      )
                  "
                  @update:model-value="(value) => changeRowFontSize(section, row, value)"
                />
                <span class="row-config__unit">px</span>
                <el-button
                  v-if="row.fontSize !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowFontSize(section, row, null)"
                >
                  自动
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">田字格大小</span>
                <el-input-number
                  :model-value="row.cellSize"
                  :min="ROW_CELL_SIZE_RANGE.min"
                  :max="ROW_CELL_SIZE_RANGE.max"
                  :step="1"
                  :value-on-clear="null"
                  size="small"
                  controls-position="right"
                  placeholder="自动"
                  @mousedown.capture="
                    (event) =>
                      stepRowValueFromAuto(
                        event,
                        row.cellSize === null,
                        row.effectiveCellSize,
                        ROW_CELL_SIZE_RANGE,
                        (value) => changeRowCellSize(section, row, value)
                      )
                  "
                  @update:model-value="(value) => changeRowCellSize(section, row, value)"
                />
                <span class="row-config__unit">px</span>
                <el-button
                  v-if="row.cellSize !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowCellSize(section, row, null)"
                >
                  自动
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">对齐方式</span>
                <div class="row-config__aligns">
                  <button
                    v-for="option in ROW_ALIGN_OPTIONS"
                    :key="option.value"
                    type="button"
                    class="row-config__align"
                    :class="{ 'row-config__align--active': effectiveRowAlign(row) === option.value }"
                    @click="changeRowAlign(section, row, option.value)"
                  >
                    {{ option.label }}
                  </button>
                </div>
                <el-button v-if="row.align" link size="small" @click="changeRowAlign(section, row, null)">
                  默认
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">显示田字格</span>
                <el-switch
                  :model-value="row.showGrid !== null ? row.showGrid : true"
                  size="small"
                  @change="(value) => changeRowShowGrid(section, row, value)"
                />
                <el-button
                  v-if="row.showGrid !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowShowGrid(section, row, null)"
                >
                  默认
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">显示拼音</span>
                <el-switch
                  :model-value="row.showPinyin !== null ? row.showPinyin : true"
                  size="small"
                  @change="(value) => changeRowShowPinyin(section, row, value)"
                />
                <el-button
                  v-if="row.showPinyin !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowShowPinyin(section, row, null)"
                >
                  默认
                </el-button>
              </div>

              <div class="row-config__field">
                <span class="row-config__label">显示答案</span>
                <el-switch
                  :model-value="row.showAnswer !== null ? row.showAnswer : options.showAnswer"
                  size="small"
                  @change="(value) => changeRowShowAnswer(section, row, value)"
                />
                <el-button
                  v-if="row.showAnswer !== null"
                  link
                  size="small"
                  type="primary"
                  @click="changeRowShowAnswer(section, row, null)"
                >
                  默认
                </el-button>
              </div>

              <div class="row-config__tip">开关作用于本行每个字，点击单个字格仍可单独调整。</div>

              <div class="row-config__actions">
                <el-button type="primary" plain size="small" :icon="Plus" @click="addWordAfterRow(section, row)">
                  添加词语
                </el-button>
                <span class="row-config__tip">添加到本行末尾，放不下时自动换行</span>
              </div>
            </div>
          </el-popover>

          <div
            v-for="item in row.items"
            :key="item.id"
            class="item"
            :class="[dropClass(section.id, item.id), { 'item--dragging': isDraggingItem(item.id) }]"
            :style="[itemRowStyle(row), itemBoxStyle(row, item)]"
            :data-word-id="item.id"
            :data-section-id="section.id"
          >
            <div class="item__body" :style="{ width: `${item.width}px` }">
              <div v-if="!exporting" class="item__actions" :style="itemActionsStyle" @click.stop>
                <button
                  type="button"
                  class="item__btn item__btn--drag"
                  title="拖动调整顺序"
                  aria-label="拖动调整顺序"
                  @pointerdown="startDrag(section.id, item.id, $event)"
                >
                  <Rank />
                </button>
                <button
                  type="button"
                  class="item__btn item__btn--danger"
                  title="删除词语"
                  aria-label="删除词语"
                  @click.stop="emit('delete-item', section.id, item.id)"
                >
                  <Delete />
                </button>
              </div>

              <div v-for="line in item.lines" :key="line.key" class="item__line" :style="lineStyle(line, row)">
                <div class="item__pinyin" :style="pinyinRowStyle(row)">
                  <span
                    v-for="(glyph, index) in line.glyphs"
                    :key="index"
                    class="syllable"
                    :class="{
                      'syllable--active': glyph === selectedGlyph,
                      'syllable--hidden': !shouldShowPinyin(glyph, row)
                    }"
                    :style="syllableStyle(row)"
                    @click="selectGlyph(glyph, $event, row)"
                  >
                    {{ glyph.pinyin || '' }}
                  </span>
                </div>

                <div class="item__cells" :class="{ 'item__cells--joined': options.joinCells }" :style="cellsStyle(row)">
                  <span
                    v-for="(glyph, index) in line.glyphs"
                    :key="index"
                    class="cell"
                    :class="{
                      'cell--active': glyph === selectedGlyph,
                      'cell--plain': !shouldShowGrid(glyph, row)
                    }"
                    :style="cellStyle(row)"
                    @click="selectGlyph(glyph, $event, row)"
                  >
                    <i class="cell__line cell__line--h"></i>
                    <i class="cell__line cell__line--v"></i>
                    <span v-if="shouldShowChar(glyph, row)" class="cell__char" :style="charStyle(row)">{{ glyph.char }}</span>
                  </span>
                </div>
              </div>

              <button
                v-if="item.breakAfter && !exporting"
                type="button"
                class="item__break"
                title="移除换行符，与下一行合并"
                aria-label="移除换行符"
                @click.stop="emit('remove-break', section.id, item.id)"
              >
                <span class="item__break-tag">{{ '\\n' }}</span>
                <span class="item__break-close" aria-hidden="true">×</span>
              </button>
            </div>
          </div>
        </div>
      </div>

      <div v-if="!section.rows.length && !exporting" class="paper__empty" :style="itemStyle">
        <button
          type="button"
          class="paper__add"
          @click="emit('add-word', { sectionId: section.id, afterItemId: null })"
        >
          ＋ 添加词语
        </button>
      </div>
    </section>
  </div>
</template>

<style scoped lang="scss">
.paper {
  box-sizing: border-box;
  font-family: 'Kaiti SC', KaiTi, 'Songti SC', SimSun, serif;
  line-height: 1.4;
}

.paper__section {
  position: relative;

  &--drop {
    outline: 2px dashed var(--el-color-primary-light-5);
    outline-offset: 4px;
  }
}

.paper__title {
  font-weight: 700;
  letter-spacing: 0.5px;
  border-radius: 3px;
  cursor: pointer;
  transition: background-color 0.15s;

  &:hover {
    background-color: var(--el-color-primary-light-9);
  }
}

.paper__title-text {
  position: relative;
  display: inline-block;
}

.paper__title-actions {
  position: absolute;
  top: 0;
  bottom: 0;
  left: 100%;
  display: flex;
  align-items: center;
  padding-left: 4px;
  opacity: 0;
  pointer-events: none;
  transition: opacity 0.15s;
}

.paper__title:hover .paper__title-actions,
.paper__title:focus-within .paper__title-actions {
  opacity: 1;
  pointer-events: auto;
}

.paper__title-del {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 22px;
  height: 22px;
  padding: 0;
  border: 1px solid var(--el-border-color);
  border-radius: 4px;
  background-color: var(--el-bg-color-overlay);
  color: var(--el-text-color-secondary);
  cursor: pointer;
  transition: color 0.15s, border-color 0.15s, background-color 0.15s;

  svg {
    width: 13px;
    height: 13px;
  }

  &:hover {
    border-color: var(--el-color-danger-light-5);
    background-color: var(--el-color-danger-light-9);
    color: var(--el-color-danger);
  }
}

.paper__empty {
  display: flex;
  margin-top: 2px;
}

.paper__add {
  padding: 5px 12px;
  border: 1px dashed var(--el-border-color);
  border-radius: 4px;
  background-color: transparent;
  color: var(--el-color-primary);
  font-family: inherit;
  font-size: 12px;
  line-height: 1.4;
  cursor: pointer;
  transition: border-color 0.15s, background-color 0.15s;

  &:hover {
    border-color: var(--el-color-primary);
    background-color: var(--el-color-primary-light-9);
  }
}

.row-config-trigger {
  position: absolute;
  top: 0;
  right: calc(100% + 2px);
  z-index: 4;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 20px;
  height: 20px;
  padding: 0;
  border: 1px solid var(--el-border-color);
  border-radius: 5px;
  background-color: var(--el-bg-color-overlay);
  color: var(--el-text-color-secondary);
  cursor: pointer;
  opacity: 0.45;
  transition: opacity 0.15s, color 0.15s, border-color 0.15s, background-color 0.15s;

  svg {
    width: 12px;
    height: 12px;
  }

  &:hover,
  &--open {
    opacity: 1;
    border-color: var(--el-color-primary-light-5);
    background-color: var(--el-color-primary-light-9);
    color: var(--el-color-primary);
  }

  &--active {
    opacity: 1;
    border-color: var(--el-color-primary-light-5);
    color: var(--el-color-primary);
  }
}

.row-config {
  display: flex;
  flex-direction: column;
  gap: 10px;
  color: var(--el-text-color-regular);
  font-size: 12px;

  &__head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  &__title {
    color: var(--el-text-color-primary);
    font-size: 13px;
    font-weight: 600;
  }

  &__count {
    color: var(--el-text-color-secondary);
  }

  &__badge {
    margin-left: auto;
    padding: 0 6px;
    border-radius: 999px;
    background-color: var(--el-color-primary-light-9);
    color: var(--el-color-primary);
    font-size: 10px;
    line-height: 18px;
  }

  &__words {
    overflow: hidden;
    padding: 5px 8px;
    border-radius: 4px;
    background-color: var(--el-fill-color-light);
    color: var(--el-text-color-secondary);
    font-size: 11px;
    line-height: 1.5;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  &__field {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
    min-height: 26px;
  }

  &__label {
    flex: none;
    width: 64px;
    color: var(--el-text-color-secondary);
    white-space: nowrap;
  }

  &__unit {
    color: var(--el-text-color-placeholder);
    font-size: 11px;
  }

  &__aligns {
    display: flex;
    flex: 1;
    flex-wrap: wrap;
    gap: 4px;
    min-width: 0;
  }

  &__align {
    min-width: 34px;
    height: 24px;
    padding: 0 6px;
    border: 1px solid var(--el-border-color);
    border-radius: 4px;
    background-color: var(--el-bg-color-overlay);
    color: var(--el-text-color-regular);
    font-size: 12px;
    line-height: 22px;
    cursor: pointer;
    transition: border-color 0.15s, color 0.15s, background-color 0.15s;

    &:hover {
      border-color: var(--el-color-primary-light-5);
      color: var(--el-color-primary);
    }

    &--active {
      border-color: var(--el-color-primary);
      background-color: var(--el-color-primary-light-9);
      color: var(--el-color-primary);
      font-weight: 600;
    }
  }

  &__actions {
    display: flex;
    align-items: center;
    gap: 8px;
    padding-top: 8px;
    border-top: 1px solid var(--el-border-color-lighter);

    .el-button {
      flex: none;
      margin-left: 0;
    }
  }

  &__tip {
    color: var(--el-text-color-placeholder);
    font-size: 11px;
    line-height: 1.4;
  }

  :deep(.el-input-number) {
    width: 88px;
  }
}

.paper__title-input {
  display: block;
  box-sizing: border-box;
  width: 100%;
  padding: 0;
  border: none;
  border-bottom: 1px dashed var(--el-color-primary);
  outline: none;
  background-color: transparent;
  color: inherit;
  font-weight: 700;
  letter-spacing: 0.5px;
  line-height: 1.4;
}

.item {
  position: relative;
  display: flex;
  flex-shrink: 0;
  min-width: 0;

  &--dragging {
    opacity: 0.35;
    pointer-events: none;
  }

  &--drop-before::before,
  &--drop-after::after {
    content: '';
    position: absolute;
    top: 0;
    bottom: 0;
    width: 2px;
    border-radius: 1px;
    background-color: var(--el-color-primary);
    pointer-events: none;
  }

  &--drop-before::before {
    left: -6px;
  }

  &--drop-after::after {
    right: -6px;
  }
}

.item__body {
  position: relative;
  flex: none;
}

.item__actions {
  position: absolute;
  z-index: 5;
  top: calc(100% + 2px);
  left: 50%;
  display: flex;
  align-items: center;
  gap: 1px;
  padding: 2px;
  border: 1px solid var(--el-border-color-lighter);
  border-radius: 4px;
  background-color: var(--el-bg-color-overlay);
  box-shadow: var(--el-box-shadow-lighter);
  opacity: 0;
  pointer-events: none;
  transition: opacity 0.15s;

  &::before {
    content: '';
    position: absolute;
    top: -6px;
    right: 0;
    left: 0;
    height: 6px;
  }

  &::after {
    content: '';
    position: absolute;
    top: -4px;
    left: 50%;
    width: 7px;
    height: 7px;
    border-top: 1px solid var(--el-border-color-lighter);
    border-left: 1px solid var(--el-border-color-lighter);
    background-color: var(--el-bg-color-overlay);
    transform: translateX(-50%) rotate(45deg);
  }
}

.item:hover > .item__body > .item__actions,
.item:focus-within > .item__body > .item__actions {
  opacity: 1;
  pointer-events: auto;
}

.item__break {
  position: absolute;
  left: calc(100% + 4px);
  bottom: 0;
  z-index: 3;
  display: inline-flex;
  align-items: center;
  gap: 2px;
  height: 18px;
  padding: 0 4px;
  border: 1px dashed var(--el-color-warning);
  border-radius: 4px;
  background-color: var(--el-color-warning-light-9);
  color: var(--el-color-warning-dark-2);
  font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  font-size: 10px;
  line-height: 1;
  white-space: nowrap;
  cursor: pointer;
  transition: border-color 0.15s, color 0.15s, background-color 0.15s;

  &:hover,
  &:focus-visible {
    border-style: solid;
    border-color: var(--el-color-danger);
    background-color: var(--el-color-danger-light-9);
    color: var(--el-color-danger);
    outline: none;
  }

  &-tag {
    flex: none;
  }

  &-close {
    flex: none;
    font-family: inherit;
    font-size: 11px;
    font-weight: 700;
    line-height: 1;
  }
}

.item__btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 18px;
  height: 18px;
  padding: 0;
  border: none;
  border-radius: 3px;
  background-color: transparent;
  color: var(--el-text-color-secondary);
  cursor: pointer;
  transition: background-color 0.15s, color 0.15s;

  svg {
    width: 12px;
    height: 12px;
  }

  &:hover:not(:disabled) {
    background-color: var(--el-color-primary-light-9);
    color: var(--el-color-primary);
  }

  &:disabled {
    cursor: not-allowed;
    opacity: 0.35;
  }

  &--drag {
    cursor: grab;
    touch-action: none;

    &:active {
      cursor: grabbing;
    }
  }

  &--danger:hover:not(:disabled) {
    background-color: var(--el-color-danger-light-9);
    color: var(--el-color-danger);
  }
}

.item__pinyin {
  overflow: visible;
}

.syllable {
  cursor: pointer;
  border-radius: 3px;
  transition: background-color 0.15s, color 0.15s;

  &:hover {
    background-color: var(--el-color-primary-light-9);
  }

  &--active {
    background-color: var(--el-color-primary-light-9);
    color: var(--el-color-primary);
  }

  &--hidden {
    visibility: hidden;
  }
}

.cell {
  position: relative;
  box-sizing: border-box;
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  border: 1px solid #c2c2c2;
  background-color: transparent;
  cursor: pointer;
  transition: border-color 0.15s, box-shadow 0.15s;

  &:hover {
    border-color: var(--el-color-primary-light-5);
  }

  &--active {
    z-index: 1;
    border-color: var(--el-color-primary);
    box-shadow: 0 0 0 1px var(--el-color-primary);
  }

  &--plain {
    border-color: transparent;

    .cell__line {
      display: none;
    }

    &:hover {
      border-color: var(--el-color-primary-light-5);
    }
  }
}

.cell__line {
  position: absolute;
}

.item__cells--joined .cell:not(.cell--plain) + .cell:not(.cell--plain) {
  border-left-width: 0;
}

.cell__line--h {
  top: 50%;
  right: 5%;
  left: 5%;
  border-top: 1px dashed #cdcdcd;
}

.cell__line--v {
  top: 5%;
  bottom: 5%;
  left: 50%;
  border-left: 1px dashed #cdcdcd;
}

.cell__char {
  position: relative;
  z-index: 1;
}

:global(.is-dragging-word) {
  cursor: grabbing;
  user-select: none;
}
</style>

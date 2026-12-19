<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import Quill from 'quill'
import 'quill/dist/quill.snow.css'
import { ElMessage } from 'element-plus'
import 'element-plus/theme-chalk/el-message.css'

/**
 * 公共富文本编辑器：基于 Quill 2（Snow 主题）封装，支持 v-model 双向绑定 HTML。
 * 输出的是语义化 HTML（quill.getSemanticHTML），可直接用于预览与导出。
 *
 * 能力：
 * - 标题、字体（默认 / 宋体 / 楷体 / 黑体）、字号、加粗、斜体、下划线、删除线
 * - 字体颜色、背景色、对齐、有序 / 无序列表、引用、链接、清除格式、本地图片（base64）
 * - 图片支持调整大小与位置：点击图片出现浮层，可拖动右下角手柄或点击百分比缩放，并设置左 / 中 / 右对齐
 *
 * 用法：
 *   <RichTextEditor v-model="html" placeholder="请输入内容" :height="240" />
 * 通过 ref 可调用 getEditor / getHTML / setHTML / clear / focus。
 */

/** 自定义字体白名单，配合工具栏 font 选择器使用 */
const Font = Quill.import('formats/font')
Font.whitelist = ['song', 'kai', 'hei']
Quill.register(Font, true)

const MAX_IMAGE_SIZE = 2 * 1024 * 1024
/** 图片最小宽度（px） */
const MIN_IMAGE_WIDTH = 40

/** 图片宽度快捷比例（相对编辑区内容宽度） */
const IMAGE_SIZE_PRESETS = [
  { label: '25%', percent: 0.25 },
  { label: '50%', percent: 0.5 },
  { label: '75%', percent: 0.75 },
  { label: '100%', percent: 1 }
]

/** 图片位置（段落对齐） */
const IMAGE_ALIGN_OPTIONS = [
  { value: 'left', label: '左' },
  { value: 'center', label: '中' },
  { value: 'right', label: '右' }
]

const props = defineProps({
  /** 双向绑定的 HTML 字符串 */
  modelValue: { type: String, default: '' },
  placeholder: { type: String, default: '请输入内容…' },
  /** 编辑区高度，数字按 px 处理 */
  height: { type: [Number, String], default: 220 },
  readonly: { type: Boolean, default: false },
  /** 插入图片的大小上限（字节） */
  maxImageSize: { type: Number, default: MAX_IMAGE_SIZE }
})

const emit = defineEmits(['update:modelValue', 'change', 'ready'])

/** 工具栏配置 */
const TOOLBAR = [
  [
    { header: [1, 2, 3, false] },
    { font: [false, 'song', 'kai', 'hei'] },
    { size: ['small', false, 'large', 'huge'] }
  ],
  ['bold', 'italic', 'underline', 'strike'],
  [{ color: [] }, { background: [] }],
  [{ align: [] }],
  [{ list: 'ordered' }, { list: 'bullet' }],
  ['blockquote', 'image', 'link'],
  ['clean']
]

/** 允许的格式白名单，避免粘贴外部内容时带入无关样式 */
const FORMATS = [
  'header',
  'font',
  'size',
  'bold',
  'italic',
  'underline',
  'strike',
  'color',
  'background',
  'align',
  'list',
  'blockquote',
  'link',
  'image'
]

const wrapperRef = ref(null)
const editorRef = ref(null)
const imageBarRef = ref(null)

let quill = null
let quillRoot = null
/** 最近一次同步的 HTML，用于避免 v-model 回写造成光标跳动 */
let lastHtml = ''
/** 程序写入内容时暂停向外同步 */
let syncing = false
let fileInput = null

/** 当前选中的图片节点与拖拽缩放状态 */
let activeImage = null
let resizeState = null

/** 图片浮层状态（图片描边 + 工具条） */
const imageOverlay = reactive({
  visible: false,
  width: 0,
  maxWidth: 0,
  align: 'left',
  left: 0,
  top: 0,
  boxWidth: 0,
  boxHeight: 0,
  barLeft: 0,
  barTop: 0
})

const bodyStyle = computed(() => ({
  height: typeof props.height === 'number' ? `${props.height}px` : props.height
}))

const imageBoxStyle = computed(() => ({
  left: `${imageOverlay.left}px`,
  top: `${imageOverlay.top}px`,
  width: `${imageOverlay.boxWidth}px`,
  height: `${imageOverlay.boxHeight}px`
}))

const imageBarStyle = computed(() => ({
  left: `${imageOverlay.barLeft}px`,
  top: `${imageOverlay.barTop}px`
}))

function isBlankHtml(html) {
  if (!html) return true
  if (/<(img|video|iframe)\b/i.test(html)) return false
  return (
    html
      .replace(/<[^>]*>/g, '')
      .replace(/&nbsp;/gi, ' ')
      .trim().length === 0
  )
}

function getHtml() {
  if (!quill) return ''
  const html = quill.getSemanticHTML()
  return isBlankHtml(html) ? '' : html
}

function setHtml(value) {
  if (!quill) return
  const html = value || ''
  if (isBlankHtml(html)) {
    quill.setContents([{ insert: '\n' }], 'silent')
    return
  }
  quill.clipboard.dangerouslyPasteHTML(html, 'silent')
}

function syncModel() {
  if (!quill) return
  const html = getHtml()
  if (html === lastHtml) return
  lastHtml = html
  emit('update:modelValue', html)
  emit('change', html)
}

function applyHtml(value) {
  syncing = true
  try {
    setHtml(value)
  } finally {
    syncing = false
  }
}

/** 对外写入内容：同步写回 v-model，保持父子状态一致 */
function setValue(value) {
  closeImageOverlay()
  applyHtml(value)
  if (!quill) return

  const html = getHtml()
  if (html === lastHtml) return

  lastHtml = html
  emit('update:modelValue', html)
  emit('change', html)
}

// ---------------- 图片选择与浮层 ----------------

/** 编辑区内容可用宽度（不含左右内边距与滚动条） */
function getEditorContentWidth() {
  if (!quill) return 0
  const root = quill.root
  const style = window.getComputedStyle(root)
  const padding = (parseFloat(style.paddingLeft) || 0) + (parseFloat(style.paddingRight) || 0)
  return Math.max(80, Math.floor(root.clientWidth - padding))
}

function getActiveImageIndex() {
  if (!quill || !activeImage || !activeImage.isConnected) return -1
  const blot = Quill.find(activeImage)
  if (!blot) return -1
  return blot.offset(quill.scroll)
}

function syncImageOverlay() {
  if (!quill || !activeImage) return

  const index = getActiveImageIndex()
  if (index < 0) {
    closeImageOverlay()
    return
  }

  const rect = activeImage.getBoundingClientRect()
  const containerRect = editorRef.value?.getBoundingClientRect()

  // 图片被滚动出编辑区可视范围时收起浮层
  if (containerRect && (rect.bottom <= containerRect.top + 2 || rect.top >= containerRect.bottom - 2)) {
    closeImageOverlay()
    return
  }

  const format = quill.getFormat(index, 1)
  const maxWidth = getEditorContentWidth()
  const barWidth = imageBarRef.value?.offsetWidth || 320
  const barHeight = imageBarRef.value?.offsetHeight || 36
  const gap = 10
  const centeredLeft = rect.left + rect.width / 2 - barWidth / 2
  const maxLeft = Math.max(8, window.innerWidth - barWidth - 8)
  const below = rect.bottom + gap
  const above = rect.top - barHeight - gap

  imageOverlay.width = Math.round(rect.width)
  imageOverlay.maxWidth = maxWidth
  imageOverlay.align = format.align || 'left'
  imageOverlay.left = rect.left
  imageOverlay.top = rect.top
  imageOverlay.boxWidth = rect.width
  imageOverlay.boxHeight = rect.height
  imageOverlay.barLeft = Math.round(Math.min(maxLeft, Math.max(8, centeredLeft)))
  imageOverlay.barTop = Math.round(below + barHeight > window.innerHeight - 8 ? Math.max(8, above) : below)
  imageOverlay.visible = true
}

function selectImageNode(node) {
  if (!quill || !node) return
  activeImage = node
  syncImageOverlay()
  nextTick(syncImageOverlay)
}

function closeImageOverlay() {
  stopImageResize()
  activeImage = null
  if (!imageOverlay.visible) return
  imageOverlay.visible = false
}

function applyImageWidth(width) {
  if (!quill || !activeImage) return
  const index = getActiveImageIndex()
  if (index < 0) return

  const nextWidth = Math.round(
    Math.min(getEditorContentWidth(), Math.max(MIN_IMAGE_WIDTH, width))
  )
  if (nextWidth === imageOverlay.width) return

  quill.formatText(index, 1, 'width', String(nextWidth), 'user')
  syncImageOverlay()
}

function isImagePercentActive(percent) {
  return Math.abs(imageOverlay.width - Math.round(imageOverlay.maxWidth * percent)) <= 1
}

function setImageWidthPercent(percent) {
  if (!quill || !activeImage) return
  applyImageWidth(getEditorContentWidth() * percent)
}

function setImageAlign(align) {
  if (!quill || !activeImage) return
  const index = getActiveImageIndex()
  if (index < 0) return

  quill.formatLine(index, 1, 'align', align === 'left' ? false : align, 'user')
  syncImageOverlay()
}

function handleImageResizeMove(event) {
  if (!resizeState) return
  applyImageWidth(resizeState.startWidth + (event.clientX - resizeState.startX))
}

function stopImageResize() {
  if (!resizeState) return
  resizeState = null
  window.removeEventListener('pointermove', handleImageResizeMove)
  window.removeEventListener('pointerup', stopImageResize)
  window.removeEventListener('pointercancel', stopImageResize)
}

function startImageResize(event) {
  if (!quill || !activeImage) return
  if (event.pointerType === 'mouse' && event.button !== 0) return

  event.preventDefault()
  event.stopPropagation()
  resizeState = {
    startX: event.clientX,
    startWidth: activeImage.getBoundingClientRect().width
  }
  window.addEventListener('pointermove', handleImageResizeMove)
  window.addEventListener('pointerup', stopImageResize)
  window.addEventListener('pointercancel', stopImageResize)
}

function handleViewportChange() {
  if (imageOverlay.visible) syncImageOverlay()
}

function handleEditorClick(event) {
  const target = event.target
  if (!(target instanceof HTMLImageElement) || !quillRoot?.contains(target)) return
  selectImageNode(target)
}

function handleEditorKeydown() {
  if (imageOverlay.visible) closeImageOverlay()
}

function handleOutsidePointerDown(event) {
  if (!imageOverlay.visible) return
  const target = event.target
  if (!(target instanceof Element)) return

  // 浮层自身不关闭
  if (target.closest('.mt-rte-image-bar, .mt-rte-image-box')) return

  if (wrapperRef.value?.contains(target)) {
    // 点击编辑器内的图片交给 click 事件切换选中
    if (target.tagName === 'IMG') return
    closeImageOverlay()
    return
  }

  closeImageOverlay()
}

// ---------------- 图片上传 ----------------

function openImagePicker() {
  if (!quill || props.readonly) return
  if (!fileInput) {
    fileInput = document.createElement('input')
    fileInput.type = 'file'
    fileInput.accept = 'image/*'
    fileInput.addEventListener('change', handleImageChange)
  }
  fileInput.value = ''
  fileInput.click()
}

function insertImageEmbed(url, naturalWidth) {
  if (!quill) return

  const range = quill.getSelection(true) || { index: Math.max(0, quill.getLength() - 1), length: 0 }
  let index = Math.min(range.index, Math.max(0, quill.getLength() - 1))
  if (range.length > 0) quill.deleteText(index, range.length, 'user')

  // 仅当光标前本行已有内容时才先换行，避免在行首插入时留下空标题 / 空段落
  const [line, offset] = quill.getLine(index)
  const lineStart = index - offset
  const lineLength = Math.max(0, (line?.length() || 1) - 1)
  const lineText = lineLength > 0 ? quill.getText(lineStart, lineLength) : ''
  if (lineText.trim().length > 0 && offset > 0) {
    quill.insertText(index, '\n', 'user')
    index += 1
  }

  quill.insertEmbed(index, 'image', url, 'user')

  const contentWidth = getEditorContentWidth()
  const width = naturalWidth > 0 ? Math.min(naturalWidth, contentWidth) : contentWidth
  quill.formatText(index, 1, 'width', String(Math.max(MIN_IMAGE_WIDTH, Math.round(width))), 'user')

  // 图片后换行，留下单独的空段落供继续输入
  quill.insertText(index + 1, '\n', 'user')

  // 图片独占一个普通段落，去掉从所在行继承的列表 / 标题 / 引用等块格式；
  // 后续行若为空也清掉继承格式，若有内容则保留原格式（如标题、列表项中的剩余文字）
  const plainBlock = { list: false, header: false, blockquote: false }
  quill.formatLine(index, 1, plainBlock, 'user')
  const nextIndex = index + 2
  if (nextIndex < quill.getLength()) {
    const [nextLine, nextOffset] = quill.getLine(nextIndex)
    const nextLength = Math.max(0, (nextLine?.length() || 1) - 1)
    const nextText = nextLength > 0 ? quill.getText(nextIndex - nextOffset, nextLength) : ''
    if (nextText.trim().length === 0) quill.formatLine(nextIndex, 1, plainBlock, 'user')
  }
  quill.setSelection(nextIndex, 0, 'user')

  nextTick(() => {
    if (!quill) return
    const [leaf] = quill.getLeaf(index)
    if (leaf?.domNode?.tagName === 'IMG') selectImageNode(leaf.domNode)
  })
}

function handleImageChange() {
  const file = fileInput?.files?.[0]
  if (!file || !quill) return

  if (!file.type.startsWith('image/')) {
    ElMessage.warning('请选择图片文件')
    return
  }

  if (file.size > props.maxImageSize) {
    const limit = Math.round(props.maxImageSize / 1024 / 1024)
    ElMessage.warning(`图片不能超过 ${limit}MB，建议压缩后再插入`)
    return
  }

  const reader = new FileReader()
  reader.onload = () => {
    const url = String(reader.result || '')
    const probe = new Image()
    probe.onload = () => insertImageEmbed(url, probe.naturalWidth)
    probe.onerror = () => insertImageEmbed(url, 0)
    probe.src = url
  }
  reader.onerror = () => ElMessage.error('图片读取失败，请重试')
  reader.readAsDataURL(file)
}

// ---------------- 生命周期 ----------------

onMounted(() => {
  quill = new Quill(editorRef.value, {
    theme: 'snow',
    placeholder: props.placeholder,
    readOnly: props.readonly,
    formats: FORMATS,
    modules: {
      toolbar: {
        container: TOOLBAR,
        handlers: {
          image: openImagePicker
        }
      }
    }
  })
  quillRoot = quill.root

  lastHtml = props.modelValue || ''
  applyHtml(lastHtml)
  if (props.readonly) quill.disable()

  quill.on('text-change', () => {
    if (syncing) return
    syncModel()
    if (imageOverlay.visible) syncImageOverlay()
  })

  quillRoot.addEventListener('click', handleEditorClick)
  quillRoot.addEventListener('keydown', handleEditorKeydown)
  window.addEventListener('resize', handleViewportChange)
  window.addEventListener('scroll', handleViewportChange, true)
  document.addEventListener('pointerdown', handleOutsidePointerDown, true)

  emit('ready', quill)
})

watch(
  () => props.modelValue,
  (value) => {
    const next = value || ''
    if (!quill || next === lastHtml) return
    lastHtml = next
    closeImageOverlay()
    applyHtml(next)
  }
)

watch(
  () => props.readonly,
  (value) => {
    if (!quill) return
    if (value) {
      closeImageOverlay()
      quill.disable()
    } else {
      quill.enable()
    }
  }
)

onBeforeUnmount(() => {
  if (fileInput) {
    fileInput.removeEventListener('change', handleImageChange)
    fileInput = null
  }
  if (quillRoot) {
    quillRoot.removeEventListener('click', handleEditorClick)
    quillRoot.removeEventListener('keydown', handleEditorKeydown)
    quillRoot = null
  }
  window.removeEventListener('resize', handleViewportChange)
  window.removeEventListener('scroll', handleViewportChange, true)
  document.removeEventListener('pointerdown', handleOutsidePointerDown, true)
  stopImageResize()
  activeImage = null
  imageOverlay.visible = false
  quill = null
})

defineExpose({
  getEditor: () => quill,
  getHTML: getHtml,
  setHTML: (value) => setValue(value || ''),
  clear: () => setValue(''),
  focus: () => quill?.focus()
})
</script>

<template>
  <div ref="wrapperRef" class="rich-editor" :class="{ 'rich-editor--readonly': readonly }">
    <div ref="editorRef" class="rich-editor__body" :style="bodyStyle" />
  </div>

  <Teleport to="body">
    <template v-if="imageOverlay.visible">
      <div class="mt-rte-image-box" :style="imageBoxStyle">
        <span class="mt-rte-image-box__size">{{ imageOverlay.width }}px</span>
        <span
          class="mt-rte-image-box__handle"
          title="拖动调整图片大小"
          @pointerdown="startImageResize"
        />
      </div>

      <div
        ref="imageBarRef"
        class="mt-rte-image-bar"
        :style="imageBarStyle"
        @mousedown.prevent
      >
        <div class="mt-rte-image-bar__group">
          <span class="mt-rte-image-bar__label">大小</span>
          <button
            v-for="preset in IMAGE_SIZE_PRESETS"
            :key="preset.percent"
            type="button"
            class="mt-rte-image-bar__btn"
            :class="{ 'is-active': isImagePercentActive(preset.percent) }"
            :title="`宽度设为编辑区宽度的 ${preset.label}`"
            @click="setImageWidthPercent(preset.percent)"
          >
            {{ preset.label }}
          </button>
        </div>

        <span class="mt-rte-image-bar__divider" />

        <div class="mt-rte-image-bar__group">
          <span class="mt-rte-image-bar__label">位置</span>
          <button
            v-for="item in IMAGE_ALIGN_OPTIONS"
            :key="item.value"
            type="button"
            class="mt-rte-image-bar__btn"
            :class="{ 'is-active': imageOverlay.align === item.value }"
            :title="`图片${item.label}对齐`"
            @click="setImageAlign(item.value)"
          >
            {{ item.label }}
          </button>
        </div>
      </div>
    </template>
  </Teleport>
</template>

<style scoped lang="scss">
.rich-editor {
  overflow: hidden;
  border: 1px solid var(--el-border-color);
  border-radius: $radius-sm;
  background-color: var(--el-fill-color-blank);
  transition: border-color $duration $ease, box-shadow $duration $ease;

  &:focus-within {
    border-color: var(--el-color-primary);
    box-shadow: 0 0 0 2px var(--el-color-primary-light-8);
  }

  &--readonly :deep(.ql-toolbar) {
    display: none;
  }

  &__body {
    width: 100%;
    min-height: 120px;
  }

  // ---------------- 工具栏 ----------------
  :deep(.ql-toolbar.ql-snow) {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 2px 0;
    padding: 6px 8px;
    border: none;
    border-bottom: 1px solid var(--el-border-color-lighter);
    background-color: var(--el-fill-color-light);
  }

  :deep(.ql-snow.ql-toolbar .ql-formats) {
    display: inline-flex;
    flex-wrap: wrap;
    align-items: center;
    margin-right: 8px;
  }

  :deep(.ql-snow.ql-toolbar button) {
    width: 28px;
    height: 26px;
    padding: 4px 5px;
  }

  :deep(.ql-snow.ql-toolbar .ql-picker) {
    height: 26px;
  }

  :deep(.ql-snow.ql-toolbar .ql-picker-label) {
    padding-left: 6px;
  }

  :deep(.ql-snow.ql-toolbar .ql-picker.ql-header),
  :deep(.ql-snow.ql-toolbar .ql-picker.ql-font),
  :deep(.ql-snow.ql-toolbar .ql-picker.ql-size) {
    width: 78px;
  }

  :deep(.ql-snow .ql-stroke) {
    stroke: var(--el-text-color-regular);
  }

  :deep(.ql-snow .ql-fill) {
    fill: var(--el-text-color-regular);
  }

  :deep(.ql-snow .ql-picker) {
    color: var(--el-text-color-regular);
  }

  :deep(.ql-snow.ql-toolbar button:hover .ql-stroke),
  :deep(.ql-snow.ql-toolbar button.ql-active .ql-stroke),
  :deep(.ql-snow.ql-toolbar .ql-picker-label:hover .ql-stroke),
  :deep(.ql-snow.ql-toolbar .ql-picker-label.ql-active .ql-stroke),
  :deep(.ql-snow.ql-toolbar .ql-picker-item:hover .ql-stroke),
  :deep(.ql-snow.ql-toolbar .ql-picker-item.ql-selected .ql-stroke) {
    stroke: var(--el-color-primary);
  }

  :deep(.ql-snow.ql-toolbar button:hover .ql-fill),
  :deep(.ql-snow.ql-toolbar button.ql-active .ql-fill),
  :deep(.ql-snow.ql-toolbar .ql-picker-label:hover .ql-fill),
  :deep(.ql-snow.ql-toolbar .ql-picker-label.ql-active .ql-fill),
  :deep(.ql-snow.ql-toolbar .ql-picker-item:hover .ql-fill),
  :deep(.ql-snow.ql-toolbar .ql-picker-item.ql-selected .ql-fill) {
    fill: var(--el-color-primary);
  }

  :deep(.ql-snow .ql-picker-label:hover),
  :deep(.ql-snow .ql-picker-label.ql-active),
  :deep(.ql-snow .ql-picker-item:hover),
  :deep(.ql-snow .ql-picker-item.ql-selected) {
    color: var(--el-color-primary);
  }

  :deep(.ql-snow .ql-picker-options) {
    border-color: var(--el-border-color-lighter);
    background-color: var(--el-bg-color-overlay);
  }

  :deep(.ql-snow .ql-picker.ql-expanded .ql-picker-label) {
    border-color: var(--el-border-color);
    color: var(--el-color-primary);
  }

  // 下拉选项中文文案（覆盖 Quill 默认英文）
  :deep(.ql-snow .ql-picker.ql-header .ql-picker-label::before),
  :deep(.ql-snow .ql-picker.ql-header .ql-picker-item::before) {
    content: '正文';
  }

  :deep(.ql-snow .ql-picker.ql-header .ql-picker-label[data-value='1']::before),
  :deep(.ql-snow .ql-picker.ql-header .ql-picker-item[data-value='1']::before) {
    content: '大标题';
  }

  :deep(.ql-snow .ql-picker.ql-header .ql-picker-label[data-value='2']::before),
  :deep(.ql-snow .ql-picker.ql-header .ql-picker-item[data-value='2']::before) {
    content: '中标题';
  }

  :deep(.ql-snow .ql-picker.ql-header .ql-picker-label[data-value='3']::before),
  :deep(.ql-snow .ql-picker.ql-header .ql-picker-item[data-value='3']::before) {
    content: '小标题';
  }

  :deep(.ql-snow .ql-picker.ql-size .ql-picker-label::before),
  :deep(.ql-snow .ql-picker.ql-size .ql-picker-item::before) {
    content: '标准';
  }

  :deep(.ql-snow .ql-picker.ql-size .ql-picker-label[data-value='small']::before),
  :deep(.ql-snow .ql-picker.ql-size .ql-picker-item[data-value='small']::before) {
    content: '小号';
  }

  :deep(.ql-snow .ql-picker.ql-size .ql-picker-label[data-value='large']::before),
  :deep(.ql-snow .ql-picker.ql-size .ql-picker-item[data-value='large']::before) {
    content: '大号';
  }

  :deep(.ql-snow .ql-picker.ql-size .ql-picker-label[data-value='huge']::before),
  :deep(.ql-snow .ql-picker.ql-size .ql-picker-item[data-value='huge']::before) {
    content: '特大';
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-label::before),
  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item::before) {
    content: '默认';
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-label[data-value='song']::before),
  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='song']::before) {
    content: '宋体';
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-label[data-value='kai']::before),
  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='kai']::before) {
    content: '楷体';
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-label[data-value='hei']::before),
  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='hei']::before) {
    content: '黑体';
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='song']::before) {
    font-family: 'Songti SC', SimSun, NSimSun, STSong, serif;
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='kai']::before) {
    font-family: 'Kaiti SC', KaiTi, STKaiti, 'KaiTi_GB2312', 'Songti SC', serif;
  }

  :deep(.ql-snow .ql-picker.ql-font .ql-picker-item[data-value='hei']::before) {
    font-family: 'PingFang SC', 'Heiti SC', SimHei, 'Microsoft YaHei', sans-serif;
  }

  // ---------------- 编辑区 ----------------
  :deep(.ql-container.ql-snow) {
    border: none;
    font-family: $font-sans;
    font-size: 14px;
  }

  :deep(.ql-editor) {
    padding: 12px 14px;
    color: var(--el-text-color-primary);
    font-size: 14px;
    line-height: 1.75;

    &.ql-blank::before {
      left: 14px;
      right: 14px;
      color: var(--el-text-color-placeholder);
      font-style: normal;
    }

    p {
      margin: 0 0 6px;
    }

    h1,
    h2,
    h3 {
      margin: 4px 0 6px;
      font-weight: 700;
      line-height: 1.4;
    }

    h1 {
      font-size: 2em;
    }

    h2 {
      font-size: 1.5em;
    }

    h3 {
      font-size: 1.17em;
    }

    ol,
    ul {
      margin: 0 0 6px;
    }

    li {
      margin: 2px 0;
    }

    blockquote {
      margin: 6px 0;
      padding: 2px 0 2px 12px;
      border-left: 3px solid var(--el-color-primary-light-5);
      color: var(--el-text-color-regular);
    }

    a {
      color: var(--el-color-primary);
      text-decoration: underline;
    }

    img {
      display: inline-block;
      max-width: 100%;
      height: auto;
      margin: 6px 0;
      border-radius: 4px;
      vertical-align: middle;
    }

    .ql-font-song {
      font-family: 'Songti SC', SimSun, NSimSun, STSong, serif;
    }

    .ql-font-kai {
      font-family: 'Kaiti SC', KaiTi, STKaiti, 'KaiTi_GB2312', 'Songti SC', serif;
    }

    .ql-font-hei {
      font-family: 'PingFang SC', 'Heiti SC', SimHei, 'Microsoft YaHei', sans-serif;
    }
  }

  // ---------------- 链接浮层 ----------------
  :deep(.ql-snow .ql-tooltip) {
    z-index: 10;
    border-color: var(--el-border-color);
    background-color: var(--el-bg-color-overlay);
    box-shadow: var(--el-box-shadow-light);
    color: var(--el-text-color-regular);
  }

  :deep(.ql-snow .ql-tooltip input[type='text']) {
    border-color: var(--el-border-color);
    background-color: var(--el-fill-color-blank);
    color: var(--el-text-color-primary);
  }

  :deep(.ql-snow .ql-tooltip a.ql-preview) {
    color: var(--el-color-primary);
  }

  :deep(.ql-snow .ql-tooltip::before) {
    content: '链接：';
  }

  :deep(.ql-snow .ql-tooltip[data-mode='link']::before) {
    content: '输入链接：';
  }

  :deep(.ql-snow .ql-tooltip a.ql-action::after) {
    content: '编辑';
  }

  :deep(.ql-snow .ql-tooltip.ql-editing a.ql-action::after) {
    content: '保存';
  }

  :deep(.ql-snow .ql-tooltip a.ql-remove::before) {
    content: '移除';
  }
}
</style>

<style lang="scss">
// 图片浮层通过 Teleport 挂到 body 下，样式不加 scoped
.mt-rte-image-box {
  position: fixed;
  z-index: 2999;
  box-sizing: border-box;
  border: 2px solid var(--el-color-primary);
  border-radius: 4px;
  pointer-events: none;

  &__size {
    position: absolute;
    top: -22px;
    left: 0;
    padding: 1px 5px;
    border-radius: 4px;
    background-color: var(--el-color-primary);
    color: #ffffff;
    font-size: 11px;
    line-height: 1.5;
    white-space: nowrap;
  }

  &__handle {
    position: absolute;
    right: -7px;
    bottom: -7px;
    width: 12px;
    height: 12px;
    box-sizing: border-box;
    border: 2px solid #ffffff;
    border-radius: 50%;
    background-color: var(--el-color-primary);
    box-shadow: 0 1px 4px rgba(0, 0, 0, 0.3);
    cursor: nwse-resize;
    pointer-events: auto;
    touch-action: none;
  }
}

.mt-rte-image-bar {
  position: fixed;
  z-index: 3000;
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 5px 8px;
  border: 1px solid var(--el-border-color-light);
  border-radius: 8px;
  background-color: var(--el-bg-color-overlay);
  box-shadow: var(--el-box-shadow-light);
  color: var(--el-text-color-regular);
  font-size: 12px;
  line-height: 1;
  user-select: none;

  &__group {
    display: inline-flex;
    align-items: center;
    gap: 2px;
  }

  &__label {
    margin-right: 2px;
    color: var(--el-text-color-secondary);
    font-size: 11px;
    white-space: nowrap;
  }

  &__btn {
    height: 24px;
    padding: 0 6px;
    border: none;
    border-radius: 5px;
    background-color: transparent;
    color: var(--el-text-color-regular);
    font-size: 11px;
    line-height: 1;
    white-space: nowrap;
    cursor: pointer;
    transition: background-color 0.2s $ease, color 0.2s $ease;

    &:hover {
      background-color: var(--el-fill-color);
      color: var(--el-color-primary);
    }

    &.is-active {
      background-color: var(--el-color-primary-light-9);
      color: var(--el-color-primary);
      font-weight: 600;
    }
  }

  &__divider {
    width: 1px;
    height: 16px;
    background-color: var(--el-border-color-lighter);
  }
}
</style>

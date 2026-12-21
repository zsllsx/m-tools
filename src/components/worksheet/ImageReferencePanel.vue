<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import {
  Close,
  Delete,
  Plus,
  Refresh,
  RefreshLeft,
  RefreshRight,
  Upload,
  View
} from '@element-plus/icons-vue'

const props = defineProps({
  active: {
    type: Boolean,
    default: false
  },
  floating: {
    type: Boolean,
    default: false
  }
})

const emit = defineEmits(['close', 'band-change', 'toggle-float', 'request-float'])

/** 行选区最小高度（占原图高度比例） */
const MIN_ROW_HEIGHT = 0.04

const images = ref([])
const activeIndex = ref(0)
const currentImage = computed(() => images.value[activeIndex.value] ?? null)

const fileInputRef = ref(null)
const rootRef = ref(null)
const rotorRef = ref(null)

const angle = ref(0)
const brightness = ref(100)
const contrast = ref(100)
const dragOver = ref(false)

let imageSeq = 0
let bandDrag = null
let autoFloatPending = false

const rotated = computed(() => Math.abs(angle.value % 180) === 90)

const filterStyle = computed(() => ({
  filter: `brightness(${brightness.value}%) contrast(${contrast.value}%)`
}))

/** 展示框宽度占满面板，高度按原图宽高比（旋转 90°/270° 时交换）自适应 */
const frameStyle = computed(() => {
  const image = currentImage.value
  const width = image?.width || 4
  const height = image?.height || 3
  return {
    aspectRatio: rotated.value ? `${height} / ${width}` : `${width} / ${height}`
  }
})

/** 图片层按原图方向居中放置，再整体旋转；尺寸按展示框宽高换算 */
const rotorStyle = computed(() => {
  const image = currentImage.value
  const width = image?.width || 4
  const height = image?.height || 3
  return {
    width: rotated.value ? `${(width / height) * 100}%` : '100%',
    height: rotated.value ? `${(height / width) * 100}%` : '100%',
    transform: `translate(-50%, -50%) rotate(${angle.value}deg)`
  }
})

const bandStyle = computed(() => {
  const image = currentImage.value
  if (!image) return null
  return {
    top: `${image.rowTop * 100}%`,
    height: `${(image.rowBottom - image.rowTop) * 100}%`
  }
})

function emitBand() {
  const image = currentImage.value
  if (!image?.width || !image?.height) {
    emit('band-change', null)
    return
  }

  emit('band-change', {
    url: image.url,
    imageWidth: image.width,
    imageHeight: image.height,
    top: image.rowTop,
    bottom: image.rowBottom,
    brightness: brightness.value,
    contrast: contrast.value
  })
}

watch([brightness, contrast], emitBand)

function resetState() {
  angle.value = 0
  brightness.value = 100
  contrast.value = 100
}

function addFiles(fileList) {
  const files = Array.from(fileList ?? []).filter((file) => file.type.startsWith('image/'))
  if (!files.length) return

  const startIndex = images.value.length
  autoFloatPending = true
  files.forEach((file) => {
    imageSeq += 1
    images.value.push({
      id: `image-${imageSeq}`,
      name: file.name || '粘贴的图片',
      url: URL.createObjectURL(file),
      rowTop: 0.3,
      rowBottom: 0.45
    })
  })

  activeIndex.value = startIndex
  resetState()
  nextTick(emitBand)
}

function pickFile() {
  fileInputRef.value?.click()
}

function onFileChange(event) {
  addFiles(event.target.files)
  event.target.value = ''
}

function selectImage(index) {
  if (index === activeIndex.value) return
  activeIndex.value = index
  resetState()
  nextTick(emitBand)
}

function removeCurrent() {
  const removed = images.value.splice(activeIndex.value, 1)[0]
  if (removed) URL.revokeObjectURL(removed.url)

  if (!images.value.length) {
    activeIndex.value = 0
    resetState()
    emitBand()
    return
  }

  activeIndex.value = Math.min(activeIndex.value, images.value.length - 1)
  resetState()
  nextTick(emitBand)
}

function onImageLoad(event) {
  const image = currentImage.value
  if (!image) return
  image.width = event.target.naturalWidth
  image.height = event.target.naturalHeight
  emitBand()

  if (autoFloatPending) {
    autoFloatPending = false
    emit('request-float')
  }
}

function onBandPointerDown(event, mode) {
  const image = currentImage.value
  if (!image?.width || !image?.height) return
  if (event.pointerType === 'mouse' && event.button !== 0) return

  event.preventDefault()
  event.stopPropagation()

  bandDrag = {
    mode,
    pointerId: event.pointerId,
    startX: event.clientX,
    startY: event.clientY,
    top: image.rowTop,
    bottom: image.rowBottom,
    angle: angle.value,
    pixelsPerImagePx: (rotorRef.value?.offsetWidth || image.width) / image.width,
    imageHeight: image.height
  }

  event.currentTarget.setPointerCapture?.(event.pointerId)
}

function onBandMove(event) {
  if (!bandDrag) return

  const image = currentImage.value
  if (!image) return

  const dx = event.clientX - bandDrag.startX
  const dy = event.clientY - bandDrag.startY
  const radians = (bandDrag.angle * Math.PI) / 180
  // 原图 y 轴在屏幕上的方向随旋转变化，换算成原图内的偏移比例
  const localPixels = (-dx * Math.sin(radians) + dy * Math.cos(radians)) / bandDrag.pixelsPerImagePx
  const delta = localPixels / bandDrag.imageHeight

  if (bandDrag.mode === 'move') {
    const height = bandDrag.bottom - bandDrag.top
    const top = Math.min(Math.max(bandDrag.top + delta, 0), 1 - height)
    image.rowTop = top
    image.rowBottom = top + height
  } else if (bandDrag.mode === 'top') {
    image.rowTop = Math.min(Math.max(bandDrag.top + delta, 0), bandDrag.bottom - MIN_ROW_HEIGHT)
  } else {
    image.rowBottom = Math.max(Math.min(bandDrag.bottom + delta, 1), bandDrag.top + MIN_ROW_HEIGHT)
  }

  emitBand()
}

function onBandUp() {
  bandDrag = null
}

function onDragOver(event) {
  if (!event.dataTransfer?.types?.includes('Files')) return
  dragOver.value = true
}

function onDragLeave(event) {
  if (!rootRef.value?.contains(event.relatedTarget)) dragOver.value = false
}

function onDrop(event) {
  dragOver.value = false
  addFiles(event.dataTransfer?.files)
}

function onPaste(event) {
  if (!props.active) return

  const files = Array.from(event.clipboardData?.files ?? []).filter((file) => file.type.startsWith('image/'))
  if (!files.length) return

  event.preventDefault()
  addFiles(files)
}

function rotate(delta) {
  if (!currentImage.value) return
  angle.value = (angle.value + delta) % 360
}

function resetAll() {
  if (!currentImage.value) return
  resetState()
  emitBand()
}

function toggleFloat() {
  emit('toggle-float')
}

onMounted(() => {
  window.addEventListener('paste', onPaste)
})

onBeforeUnmount(() => {
  window.removeEventListener('paste', onPaste)
  bandDrag = null
  emit('band-change', null)
  images.value.forEach((image) => URL.revokeObjectURL(image.url))
})
</script>

<template>
  <aside
    ref="rootRef"
    class="image-ref"
    :class="{ 'is-dragover': dragOver }"
    @dragover.prevent="onDragOver"
    @dragleave="onDragLeave"
    @drop.prevent="onDrop"
  >
    <header class="image-ref__head">
      <div class="image-ref__title">
        <span>原图对照</span>
        <span v-if="images.length" class="image-ref__count">{{ activeIndex + 1 }}/{{ images.length }}</span>
      </div>
      <div class="image-ref__head-actions">
        <el-button text size="small" :icon="Plus" @click="pickFile">添加</el-button>
        <el-button text size="small" :icon="Close" @click="emit('close')">收起</el-button>
      </div>
    </header>

    <template v-if="currentImage">
      <div class="image-ref__toolbar">
        <el-button text size="small" title="向左旋转" aria-label="向左旋转" :icon="RefreshLeft" @click="rotate(-90)" />
        <el-button text size="small" title="向右旋转" aria-label="向右旋转" :icon="RefreshRight" @click="rotate(90)" />
        <el-button text size="small" title="重置视图" aria-label="重置视图" :icon="Refresh" @click="resetAll" />
        <span class="image-ref__spacer" />
        <el-button text size="small" title="移除当前原图" aria-label="移除当前原图" :icon="Delete" @click="removeCurrent" />
      </div>

      <div class="image-ref__stage">
        <div class="image-ref__frame" :style="frameStyle">
          <div ref="rotorRef" class="image-ref__rotor" :style="rotorStyle">
            <img
              class="image-ref__img"
              :src="currentImage.url"
              :alt="currentImage.name"
              :style="filterStyle"
              draggable="false"
              @load="onImageLoad"
            />

            <div
              v-if="currentImage.width && bandStyle"
              class="image-ref__band"
              :class="{ 'is-rotated': rotated }"
              :style="bandStyle"
              title="拖动选区上下移动，拖上下边缘调整高度"
              @pointerdown.stop="onBandPointerDown($event, 'move')"
              @pointermove.stop="onBandMove"
              @pointerup.stop="onBandUp"
              @pointercancel.stop="onBandUp"
            >
              <span
                class="image-ref__band-handle image-ref__band-handle--top"
                @pointerdown.stop="onBandPointerDown($event, 'top')"
              ></span>
              <span
                class="image-ref__band-handle image-ref__band-handle--bottom"
                @pointerdown.stop="onBandPointerDown($event, 'bottom')"
              ></span>
            </div>
          </div>
        </div>
      </div>

      <div class="image-ref__filters">
        <label class="image-ref__filter">
          <span>亮度</span>
          <input v-model.number="brightness" type="range" min="50" max="150" step="5" />
        </label>
        <label class="image-ref__filter">
          <span>对比度</span>
          <input v-model.number="contrast" type="range" min="50" max="200" step="5" />
        </label>
      </div>

      <p class="image-ref__row-hint">拖动选区可上下移动，拖上下边缘调整高度</p>

      <div class="image-ref__actions">
        <el-button
          size="small"
          :type="floating ? 'primary' : ''"
          :plain="floating"
          :icon="View"
          :disabled="!currentImage.width"
          @click="toggleFloat"
        >
          {{ floating ? '取消悬浮对照' : '悬浮到预览对照' }}
        </el-button>
      </div>

      <div v-if="images.length > 1" class="image-ref__thumbs">
        <button
          v-for="(image, index) in images"
          :key="image.id"
          type="button"
          class="image-ref__thumb"
          :class="{ 'is-active': index === activeIndex }"
          :title="image.name"
          @click="selectImage(index)"
        >
          <img :src="image.url" alt="" />
        </button>
      </div>
    </template>

    <div
      v-else
      class="image-ref__empty"
      role="button"
      tabindex="0"
      @click="pickFile"
      @keydown.enter.prevent="pickFile"
      @keydown.space.prevent="pickFile"
    >
      <el-icon><Upload /></el-icon>
      <p>选择、拖拽或粘贴题目原图</p>
      <span>图片只在本地浏览器中查看，不会上传</span>
    </div>

    <input
      ref="fileInputRef"
      class="image-ref__file"
      type="file"
      accept="image/*"
      multiple
      @change="onFileChange"
    />
  </aside>
</template>

<style scoped lang="scss">
.image-ref {
  display: flex;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
  overflow: hidden;
  border: 1px solid var(--el-border-color-lighter);
  border-radius: $radius;
  background-color: var(--el-bg-color-overlay);

  &.is-dragover {
    border-color: var(--el-color-primary);
    box-shadow: 0 0 0 1px var(--el-color-primary);
  }

  &__head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    padding: 6px 10px 6px 12px;
    border-bottom: 1px solid var(--el-border-color-lighter);
    background-color: var(--el-bg-color-overlay);
  }

  &__title {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--el-text-color-regular);
    font-size: 12px;
    font-weight: 600;
    white-space: nowrap;
  }

  &__count {
    color: var(--el-text-color-placeholder);
    font-weight: 400;
  }

  &__head-actions {
    display: flex;
    align-items: center;

    .el-button {
      margin-left: 0;
    }
  }

  &__toolbar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 2px;
    padding: 6px 8px;
    border-bottom: 1px solid var(--el-border-color-lighter);
    color: var(--el-text-color-secondary);
    font-size: 12px;

    .el-button {
      margin-left: 0;
    }
  }

  &__spacer {
    flex: 1;
  }

  &__stage {
    flex: 1;
    min-height: 0;
    padding: 10px 0;
    overflow: auto;
    overscroll-behavior: contain;
    background-color: var(--el-fill-color-light);
  }

  &__frame {
    position: relative;
    width: 100%;
  }

  &__rotor {
    position: absolute;
    top: 50%;
    left: 50%;
    transform-origin: center center;
    will-change: transform;
  }

  &__img {
    display: block;
    width: 100%;
    height: 100%;
    max-width: none;
    max-height: none;
    pointer-events: none;
    user-select: none;
    will-change: filter;
  }

  &__band {
    position: absolute;
    left: 0;
    right: 0;
    z-index: 2;
    box-sizing: border-box;
    border-top: 2px solid var(--el-color-primary);
    border-bottom: 2px solid var(--el-color-primary);
    background-color: rgba(64, 158, 255, 0.12);
    background-color: color-mix(in srgb, var(--el-color-primary) 14%, transparent);
    cursor: grab;
    touch-action: none;

    &:active {
      cursor: grabbing;
    }

    &.is-rotated {
      cursor: ew-resize;

      &:active {
        cursor: ew-resize;
      }
    }
  }

  &__band-handle {
    position: absolute;
    left: 50%;
    width: 36px;
    height: 10px;
    margin-left: -18px;
    border-radius: 5px;
    background-color: var(--el-color-primary);
    box-shadow: 0 1px 4px rgba(0, 0, 0, 0.3);
    cursor: ns-resize;
    touch-action: none;

    &--top {
      top: -5px;
    }

    &--bottom {
      bottom: -5px;
    }
  }

  &__band.is-rotated &__band-handle {
    cursor: ew-resize;
  }

  &__filters {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 8px;
    padding: 8px 12px;
    border-top: 1px solid var(--el-border-color-lighter);
    color: var(--el-text-color-secondary);
    font-size: 11px;
  }

  &__filter {
    display: flex;
    align-items: center;
    gap: 6px;

    input[type='range'] {
      flex: 1;
      min-width: 0;
      accent-color: var(--el-color-primary);
    }
  }

  &__row-hint {
    margin: 0;
    padding: 0 12px 8px;
    color: var(--el-text-color-placeholder);
    font-size: 11px;
    line-height: 1.5;
  }

  &__actions {
    padding: 0 12px 10px;

    .el-button {
      width: 100%;
      margin-left: 0;
    }
  }

  &__thumbs {
    display: flex;
    gap: 6px;
    padding: 8px 10px;
    overflow-x: auto;
    border-top: 1px solid var(--el-border-color-lighter);
  }

  &__thumb {
    flex: none;
    width: 52px;
    height: 40px;
    padding: 0;
    overflow: hidden;
    border: 2px solid transparent;
    border-radius: 4px;
    background-color: var(--el-fill-color-light);
    cursor: pointer;

    img {
      width: 100%;
      height: 100%;
      object-fit: cover;
      display: block;
    }

    &.is-active {
      border-color: var(--el-color-primary);
    }
  }

  &__empty {
    display: flex;
    flex: 1;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 6px;
    min-height: 260px;
    padding: 24px 16px;
    background-color: var(--el-fill-color-light);
    color: var(--el-text-color-secondary);
    cursor: pointer;
    outline: none;
    text-align: center;

    .el-icon {
      color: var(--el-text-color-placeholder);
      font-size: 32px;
    }

    p {
      margin: 0;
      color: var(--el-text-color-regular);
      font-size: 13px;
    }

    span {
      color: var(--el-text-color-placeholder);
      font-size: 11px;
    }

    &:hover,
    &:focus-visible {
      color: var(--el-color-primary);
    }
  }

  &__file {
    display: none;
  }
}
</style>

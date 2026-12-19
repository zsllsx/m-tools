/** A4 纸张尺寸（96dpi），与看拼音写词语保持一致 */
export const PAPER_WIDTH = 794
export const PAPER_HEIGHT = 1123

/** 纸张内边距（px），尽量收窄以给格子留出更多空间 */
export const PAPER_PADDING = { x: 36, y: 40 }

/** A4 页面可用内容宽度 */
export const PAPER_CONTENT_WIDTH = PAPER_WIDTH - PAPER_PADDING.x * 2

/** 列数与行数的可调范围 */
export const GRID_LIMITS = {
  columns: { min: 8, max: 30 },
  rows: { min: 2, max: 40 }
}

/** 字数提示方式 */
export const COUNT_MODES = [
  { value: 'hundred', label: '每 100 字' },
  { value: 'row', label: '每行末尾' }
]

/** 常用规格（按 20 列折算字数） */
export const GRID_PRESETS = [
  { label: '100 字', columns: 20, rows: 5 },
  { label: '200 字', columns: 20, rows: 10 },
  { label: '300 字', columns: 20, rows: 15 },
  { label: '400 字', columns: 20, rows: 20 }
]

/** 格子颜色预置（首个为默认的深灰色） */
export const LINE_COLOR_PRESETS = ['#555555', '#6fa88a', '#d48f8f', '#e07979', '#5b8dd6', '#8f86b8']

/** 作文题默认配置（字体、字号在富文本编辑器中调整，不在此配置） */
export const ESSAY_DEFAULT_OPTIONS = {
  columns: 20,
  rows: 15,
  showCount: true,
  countMode: 'hundred',
  /** 是否在格内绘制田字格虚线十字（与看拼音写词语的田字格样式一致） */
  showTianzige: true,
  lineColor: '#555555'
}

/** 示例作文题（富文本 HTML，与 Quill 输出格式保持一致） */
export const SAMPLE_PROMPT = [
  '<h2>那一刻，我长大了</h2>',
  '<p>在你的成长过程中，一定有那么一刻，让你突然觉得自己长大了。也许是学会了体谅家人，也许是独自面对了一次困难，也许是第一次主动承担起责任……</p>',
  '<p>请以<strong>“那一刻，我长大了”</strong>为题，写一篇记叙文。</p>',
  '<p><strong>要求：</strong></p>',
  '<ol><li>围绕中心，把事情经过写具体，写出自己的真实感受。</li>',
  '<li>语句通顺，书写工整，正确使用标点符号。</li>',
  '<li>不少于 300 字，文中不得出现真实的校名和人名。</li></ol>'
].join('')

/** 把输入值规范到指定范围的整数，非法值回退为默认值 */
export function normalizeGridValue(value, range, fallback) {
  const size = Math.round(Number(value))
  if (!Number.isFinite(size) || size <= 0) return fallback
  return Math.min(range.max, Math.max(range.min, size))
}

/**
 * 计算格子布局：格子始终占满 A4 内容宽度，
 * 字数提示直接落在纸张右侧页边距内，不挤占格子宽度、也不改变格子大小。
 */
export function getGridMetrics(columns) {
  return {
    gridWidth: PAPER_CONTENT_WIDTH,
    cellSize: PAPER_CONTENT_WIDTH / columns
  }
}

/**
 * 计算字数提示所在行与对应累计字数。
 * - row：每一行末尾都标注累计字数
 * - hundred：在累计字数首次达到 100 的倍数的行末标注该行结束时的累计字数
 */
export function getCountHints(columns, rows, mode = 'hundred') {
  const hints = []

  if (mode === 'row') {
    for (let row = 1; row <= rows; row += 1) {
      hints.push({ row, count: row * columns })
    }
    return hints
  }

  let milestone = 100
  for (let row = 1; row <= rows; row += 1) {
    const count = row * columns
    if (count >= milestone) {
      hints.push({ row, count })
      milestone = (Math.floor(count / 100) + 1) * 100
    }
  }
  return hints
}

/** 富文本中是否含有可显示内容（文字或图片） */
export function hasRichContent(html) {
  if (!html) return false
  if (/<(img|video|iframe)\b/i.test(html)) return true
  return html
    .replace(/<[^>]*>/g, '')
    .replace(/&nbsp;/gi, ' ')
    .trim().length > 0
}

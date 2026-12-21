import doubaoLogo from '@/assets/ai/logo/doubao.png'
import qwenLogo from '@/assets/ai/logo/qwen-light.png'
import deepseekLogo from '@/assets/ai/logo/deepseek.svg'
import yuanbaoLogo from '@/assets/ai/logo/yuanbao.png'
import kimiLogo from '@/assets/ai/logo/kimi.png'
import wenxinLogo from '@/assets/ai/logo/wenxin.svg'
import chatglmLogo from '@/assets/ai/logo/chatglm.png'
import xinghuoLogo from '@/assets/ai/logo/xinghuo.svg'
import minimaxLogo from '@/assets/ai/logo/minimax.png'
import doubaoImage from '@/assets/ai/image/doubao.webp'
import qwenImage from '@/assets/ai/image/qwen.webp'
import deepseekImage from '@/assets/ai/image/deepseek.webp'
import kimiImage from '@/assets/ai/image/kimi.webp'
import wenxinImage from '@/assets/ai/image/wenxin.webp'
import glmImage from '@/assets/ai/image/glm.webp'
import minimaxImage from '@/assets/ai/image/minimax.webp'

/**
 * 国内热门免费 AI 对话助手快捷入口。
 *
 * 字段说明：
 * - id:      唯一标识
 * - name:    产品名称
 * - company: 所属公司
 * - badge:   图标兜底文字（logo 为空或加载失败时展示）
 * - logo:    官方品牌图标地址，来源于各产品官网 / 官方应用图标；后续新增入口的 logo 放到 assets/ai/logo/，AI 形象图放到 assets/ai/image/
 * - image:   AI 形象图（可选），放入 assets/ai/image/，没有则卡片不展示形象
 * - url:     官网对话入口
 * - desc:    一句话特点与适用场景
 * - pricing: 免费策略简述
 * - groups:  场景分组 key（可多选，对应 aiChatGroups）
 * - tags:    展示与搜索关键词
 */
export const aiChatGroups = [
  { key: 'general', name: '综合全能' },
  { key: 'reasoning', name: '推理编程' },
  { key: 'office', name: '办公文档' },
  { key: 'longtext', name: '长文本' },
  { key: 'search', name: '搜索问答' },
  { key: 'voice', name: '语音教育' },
  { key: 'creative', name: '创作陪伴' }
]

export const aiChats = [
  {
    id: 'doubao',
    name: '豆包',
    company: '字节跳动',
    badge: '豆',
    logo: doubaoLogo,
    image: doubaoImage,
    url: 'https://www.doubao.com/chat/',
    desc: '语音对话自然，聊天、写作、识图与基础生图一体，适合日常综合使用。',
    pricing: '基础免费',
    groups: ['general', 'voice', 'creative'],
    tags: ['日常助手', '语音', '多模态']
  },
  {
    id: 'qianwen',
    name: '千问',
    company: '阿里巴巴',
    badge: '千',
    logo: qwenLogo,
    image: qwenImage,
    url: 'https://www.tongyi.com/',
    desc: '综合能力均衡，文档解析、PPT、表格与办公任务表现突出，适合办公学习。',
    pricing: '基础免费',
    groups: ['general', 'office'],
    tags: ['文档处理', 'PPT', '表格']
  },
  {
    id: 'deepseek',
    name: 'DeepSeek',
    company: '深度求索',
    badge: 'DS',
    logo: deepseekLogo,
    image: deepseekImage,
    url: 'https://chat.deepseek.com/',
    desc: '推理、数学与编程能力突出，开源且网页端即可使用，适合代码与硬核问题。',
    pricing: '默认免费',
    groups: ['reasoning'],
    tags: ['代码', '数学', '开源']
  },
  {
    id: 'yuanbao',
    name: '腾讯元宝',
    company: '腾讯',
    badge: '元',
    logo: yuanbaoLogo,
    url: 'https://yuanbao.tencent.com/',
    desc: '接入混元与 DeepSeek 双模型，联动微信生态，长文总结与文件解析顺手。',
    pricing: '基础免费',
    groups: ['general', 'office', 'search'],
    tags: ['微信生态', '文件解析', '公众号']
  },
  {
    id: 'kimi',
    name: 'Kimi',
    company: '月之暗面',
    badge: 'K',
    logo: kimiLogo,
    image: kimiImage,
    url: 'https://www.kimi.com/',
    desc: '超长上下文见长，适合一次读懂论文、合同、财报等长篇资料。',
    pricing: '基础免费',
    groups: ['longtext', 'office'],
    tags: ['超长上下文', '论文', '财报']
  },
  {
    id: 'wenxin',
    name: '文心一言',
    company: '百度',
    badge: '文',
    logo: wenxinLogo,
    image: wenxinImage,
    url: 'https://yiyan.baidu.com/',
    desc: '中文知识问答与写作扎实，结合百度搜索生态，查资料、问常识很方便。',
    pricing: '基础免费',
    groups: ['general', 'search'],
    tags: ['中文问答', '百度生态']
  },
  {
    id: 'chatglm',
    name: '智谱清言',
    company: '智谱 AI',
    badge: '智',
    logo: chatglmLogo,
    image: glmImage,
    url: 'https://chatglm.cn/',
    desc: 'GLM 系列模型，逻辑推理、代码与自动化 Agent 偏硬核，适合科研与效率任务。',
    pricing: '基础免费',
    groups: ['reasoning'],
    tags: ['GLM', '逻辑推理', 'Agent']
  },
  {
    id: 'minimax',
    name: 'MiniMax',
    company: '稀宇科技',
    badge: 'MM',
    logo: minimaxLogo,
    image: minimaxImage,
    url: 'https://agent.minimaxi.com/',
    desc: '原生通用 Agent，支持深度研究、报告撰写、PPT 与网页制作，适合多步骤复杂任务。',
    pricing: '基础免费',
    groups: ['general', 'office'],
    tags: ['Agent', '深度研究', '网页制作', 'PPT']
  },
  {
    id: 'xinghuo',
    name: '讯飞星火',
    company: '科大讯飞',
    badge: '火',
    logo: xinghuoLogo,
    url: 'https://xinghuo.xfyun.cn/',
    desc: '语音识别与合成能力突出，适合语音对话、翻译、转写与教育办公场景。',
    pricing: '基础免费',
    groups: ['voice', 'office'],
    tags: ['语音识别', '翻译', '教育']
  }
]

/** 按分组 key 取场景名称 */
export function getAiChatGroupName(key) {
  return aiChatGroups.find((group) => group.key === key)?.name || '其他'
}

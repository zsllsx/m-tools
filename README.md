# M-Tools

轻量、纯前端的在线工具箱。无需注册登录、无需后端服务，所有计算都在浏览器本地完成，输入内容不会上传到任何服务器。

- 首页工具列表：关键词搜索 + 分类筛选，配置驱动，新增工具只需改一处配置
- 主题：浅色 / 深色切换，首次访问跟随系统偏好并记忆选择
- 部署：构建产物为纯静态文件，`base: './'` + hash 路由，可直接丢到任意静态托管，刷新不会 404

## 技术栈

| 能力 | 选型 |
| --- | --- |
| 框架 | Vue 3（`<script setup>`，JavaScript） |
| 路由 | Vue Router 4（hash 模式） |
| UI | Element Plus（按需引入） |
| 构建 | Vite 7 |
| 样式 | SCSS（变量 / 混入 / 分层） |
| 字体 | Andika（拼音，单层 a/g）、系统楷体 / 宋体 / 黑体（答案） |
| 富文本 | Quill 2（封装为公共组件 `RichTextEditor.vue`） |
| 导出 | html-to-image |

## 快速开始

```bash
# 安装依赖
npm install

# 本地开发，默认 http://localhost:5273
npm run dev

# 生产构建，输出到 dist/
npm run build

# 本地预览构建产物
npm run preview
```

## 目录结构

```
m-tools/
├─ index.html                 # HTML 入口
├─ vite.config.js             # 别名、Element Plus 按需引入、SCSS 全局注入
├─ jsconfig.json              # @ 别名提示
├─ public/favicon.svg
└─ src/
   ├─ main.js                 # 应用入口
   ├─ App.vue
   ├─ router/index.js         # 路由表 + 页面标题同步
   ├─ config/
   │   ├─ app.js              # 站点信息：名称、描述、版本、页脚、功能开关
   │   └─ tools.js            # 工具清单 + 分类 + 查询辅助函数
   ├─ layouts/BasicLayout.vue # 吸顶头部、导航、主题切换、页脚
   ├─ components/
   │   ├─ ToolCard.vue        # 工具卡片
   │   ├─ RichTextEditor.vue  # 公共富文本编辑器（Quill 2 封装，字体、图片缩放与对齐）
   │   └─ worksheet/
   │       ├─ WorksheetPreview.vue # A4 试卷预览（拼音 + 田字格）
   │       └─ EssayPreview.vue     # A4 作文纸预览（富文本题目 + 方格 / 田字格 + 字数提示）
   ├─ composables/useTheme.js # 深浅色主题（localStorage + 系统偏好）
   ├─ utils/
   │   ├─ pinyin.js           # 数字声调转符号、汉字注音（pinyin-pro）
   │   ├─ worksheet.js        # 录入格式解析、校验与样式默认值
   │   ├─ essay.js            # 作文格子尺寸、字数提示与默认配置
   │   └─ download.js         # Data URL 下载、时间戳
   ├─ views/
   │   ├─ HomeView.vue        # 首页：搜索、分类筛选、卡片网格
   │   ├─ ToolView.vue        # /tools/:key 工具挂载点（未单独配置时展示占位）
   │   ├─ tools/
   │   │   ├─ PinyinWorksheet.vue  # 制题工具：看拼音写词语
   │   │   └─ EssayWorksheet.vue   # 制题工具：作文题制作
   │   ├─ AboutView.vue
   │   └─ NotFoundView.vue
   └─ assets/styles/
      ├─ index.scss           # 全局样式入口
      ├─ _variables.scss      # 编译期变量：字体、布局、圆角、品牌色、断点
      ├─ _mixins.scss         # 混入：响应式、卡片、图标块、省略、渐变文字
      ├─ _tokens.scss         # 运行时主题变量（浅色 / 深色）与 Element Plus 主色覆盖
      └─ _base.scss           # 重置、排版、滚动条、通用类
```

## 已上线工具

### 制题工具 / 看拼音写词语

左侧快捷录入，点击「生成预览」后右侧展示 A4 练习卷，可统一调整字号、田字格大小、田字格相连、每行词语数、字体颜色、背景颜色与对齐方式；支持「显示答案」开关与答案字体（楷体 / 宋体 / 黑体），并导出为 PNG 图片。

录入规则：

- `#` 开头为标题，每个标题开启一段新题目，可以写多个
- 其余每行是词语，词语之间用空格分隔；**不带空格的整句视为一个整体**，字数不限
- 词语/句子后可用括号指定拼音，音节用空格分隔、数字表示声调：`绿色(lv4 se4)` → `lǜ sè`
- 仅拼音条目直接写括号，汉字格留空：`(chun1 tian1)` → `chūn tiān`
- 未指定拼音时自动注音（含多音字处理），一个字对应一个音节
- 标点与数字单独占一个田字格，不注音，格内直接显示该字符
- 手动换行：在行尾或词语之间写 `\n`（反斜杠 + n），可指定题目换行的位置
- 长句超出页面宽度会自动换行，拼音与田字格逐格对齐
- 拼音逐格与田字格对齐，字体使用 Andika（a、g 为单层写法，声调符号完整）
- 格式不合法时给出提示，右侧预览保留上一次正确的结果
- 预览支持点击标题直接修改标题文字，点击字格快捷修改文字、拼音与声调，可单独开关每个字的「显示拼音」「显示答案」与田字格，重新生成前会提示覆盖手动修改
- 预览栏支持「新增标题」与「新增词语」（可批量输入多个词语并自动注音，或选择加入的题目），标题仅剩空题目时可直接添加词语；鼠标悬停标题可删除标题，悬停词语可拖动调整顺序（支持同题目内与跨题目）或删除词语，导出图片时会自动隐藏这些编辑按钮
- 模板中的 `\n` 手动换行会在预览对应行尾显示可移除的 `\n` 换行标记（导出图片时自动隐藏），点击移除后重新排版并自动合并下一行内容
- 预览中每一行左侧提供行配置按钮：可单独设置该行「显示模块」数量（每个词语、成语或句子各算一个模块，留空为自动）、字体大小、田字格大小（px，留空跟随全局）与对齐方式（左、右、居中、两端、均分），支持恢复自动/默认；在行配置中可直接「添加词语」，新增词语会追加到该行末尾，放不下时不自动换行，随该行溢出（必要时自动增大该行的显示模块数）；设置「显示模块」后该行固定展示对应数量的模块，不再按行宽自动换行，放不下时直接溢出；未设置数量时按行宽与字号/田字格尺寸自动换行
- 支持「对照原图」：本地选择、拖拽或粘贴上传题目原图（不上传服务器），图片按面板宽度完整展示、高度按比例自适应，可旋转、调节亮度/对比度
- 原图支持框选行区域（拖动上下移动、拖上下边缘调整高度），可悬浮到预览区域（宽度与预览区域一致，可上下拖动位置）用于逐字对照，悬浮行同步应用当前亮度/对比度，导入原图后默认开启悬浮对照
- 内置「从图片提取」提示词模板（仅拼音 / 拼音+答案），一键复制后配合 AI 视觉模型即可把题目图片转成上述录入文本，并提供豆包、DeepSeek、千问快捷入口
- 「快捷录入」标题栏提供「使用说明」按钮，点击后在弹窗内查看「原图重制指南」长图（可滚动），并支持「下载图片」保存高清 PNG 到本地

```
#一、看拼音写词语。
春天 柳树 桃花 燕子 小溪 蓝天 白云 阳光
绿色(lv4 se4) 故乡 朋友 故事 田野 农民 稻谷 丰收
#二、读拼音，写词语。
拔苗助长 守株待兔 亡羊补牢
```

### 制题工具 / 作文题制作

左侧编辑作文题目与格子参数，右侧实时预览 A4 作文纸，可一键导出 PNG 图片。

- 作文题目使用公共富文本组件 `src/components/RichTextEditor.vue`（基于 Quill 2 封装，`v-model` 绑定 HTML），支持标题、字体（默认 / 宋体 / 楷体 / 黑体）、字号、加粗 / 斜体 / 下划线 / 删除线、字体颜色与背景色、对齐、有序 / 无序列表、引用、链接及本地图片（base64 内嵌，不上传服务器）；工具栏与提示已中文化
- 图片支持调整大小与位置：插入后自动独占一个普通段落，点击图片出现浮层，拖动右下角手柄或点击 25% / 50% / 75% / 100% 调整宽度，并可设置左 / 中 / 右对齐，编辑器与预览、导出效果一致
- 作文格子按「列 × 行」生成（列数 8–30、行数 2–40），格子始终占满 A4 内容宽度、随列数自动适配为正方形，提供 100 / 200 / 300 / 400 字常用规格快捷切换
- 可开关「田字格」：开启后每个方格内绘制虚线十字（样式与看拼音写词语的田字格一致），关闭后仅保留方格线
- 字数提示可随时开启或关闭：开启后可选「每 100 字」在累计字数首次达到 100 的倍数的行末标注该行累计字数，或「每行末尾」在每行右侧标注累计字数；提示标注在纸张右侧页边距内，不占用格子宽度，也不改变格子大小
- 字体与字号直接在富文本工具栏中调整（不再单独提供版式配置模块）；格子线颜色（含预设色板，默认 `#555555`）在「作文格子」模块中设置
- 题目内容或格子参数变化时实时更新预览，内容超出 A4 高度时纸张自动向下延伸，导出时自动适配完整高度
- `RichTextEditor.vue` 作为公共组件可复用于其他工具：支持 `v-model`、`placeholder`、`height`、`readonly`、`maxImageSize`，并暴露 `getEditor()` / `getHTML()` / `setHTML()` / `clear()` / `focus()` 方法

## 新增一个工具

1. 在 `src/views/tools/` 下新建页面组件，例如 `JsonFormatter.vue`。
2. 在 `src/config/tools.js` 的 `tools` 数组中补充一条记录，并把 `status` 设为 `'ready'`：

```js
{
  key: 'json-formatter',        // 同时是路由地址 /tools/json-formatter
  name: 'JSON 格式化',
  desc: '格式化、压缩与校验 JSON，支持层级折叠。',
  icon: markRaw(Document),      // @element-plus/icons-vue 图标
  category: 'dev',              // 见 categories
  tags: ['json', '格式化'],      // 参与首页搜索
  status: 'ready'
}
```

3. 在 `src/router/index.js` 的 `tools/:key` 路由之前补一条静态子路由，避免回落到占位页：

```js
{
  path: 'tools/json-formatter',
  name: 'tool-json-formatter',
  component: () => import('@/views/tools/JsonFormatter.vue'),
  meta: { title: 'JSON 格式化' }
}
```

新增分类只需在 `src/config/tools.js` 的 `categories` 中追加，首页筛选项与计数会自动更新。

## 样式约定

- 主题相关（可随明暗切换）的颜色使用 `_tokens.scss` 中的 CSS 自定义属性，如 `var(--el-text-color-secondary)`、`var(--mt-hero-bg)`。
- 静态值（尺寸、圆角、断点、品牌色）使用 `_variables.scss` 的 SCSS 变量，如 `$radius`、`$duration`、`$primary`。
- 组件样式统一 `<style scoped lang="scss">`，BEM 命名 + SCSS 嵌套；响应式使用 `@include mobile { ... }` / `@include tablet { ... }`。
- 变量与混入已由 `vite.config.js` 的 `additionalData` 全局注入，组件样式内无需手动 `@use`。

## 部署

```bash
npm run build
```

将 `dist/` 目录内容上传到任意静态托管（GitHub Pages、Netlify、Vercel、OSS、Nginx 等）即可。由于使用 hash 路由与相对路径，无需额外的服务端重写规则，也可部署在子目录下。

### 项目部署脚本

```bash
npm run deploy
```

`npm run deploy` 通过 `scripts/run-deploy.mjs` 启动部署脚本；Windows 下会自动定位 Git for Windows 的 `bash.exe`，避免误用 WSL 的 `bash` 命令。也可以在 Git Bash 中直接执行 `bash scripts/deploy.sh`。

脚本会执行：本地构建并压缩 `dist/` → 通过 SSH/SCP 上传到服务器临时目录 → 服务器解压到同级临时目录并校验 → 将当前站点目录移到备份位置 → 启用新版本 → 清理临时文件 → 访问检查。

- 默认服务器与目录：`root@100.72.240.1:22`，站点目录 `/www/wwwroot/m-tools.catstail.cn`，旧版备份目录 `/www/wwwroot/m-tools.catstail.cn.bak`；服务器上始终只保留一份旧版备份，首次部署不生成备份。
- 更新时沿用原站点目录的属主/属组，并将旧版根目录的 `.user.ini` 复制到新版本；`__debug__` 等其他额外文件不保留（随旧版进入备份，清理旧备份前会移除 `.user.ini` 的不可修改属性）。
- SSH 默认使用本机默认密钥与 SSH 配置；也可以通过 `DEPLOY_KEY=/path/to/key` 指定私钥。`DEPLOY_HOST`、`DEPLOY_PORT`、`DEPLOY_USER`、`DEPLOY_PATH`、`DEPLOY_BACKUP_PATH` 均可用环境变量覆盖；未自动找到 Git Bash 时可设置 `DEPLOY_BASH` 指向 Git for Windows 的 `bash.exe`。
- 仅替换静态文件时不需要 reload Nginx；如果改动了 Nginx 配置需要重载，可设置 `DEPLOY_RELOAD_CMD='nginx -t && nginx -s reload'`。
- 部署后默认对 `https://m-tools.catstail.cn/` 做访问检查；跳过检查可执行 `DEPLOY_HEALTHCHECK_URL='' npm run deploy`。
- 更换站点目录时若新版本启用失败，服务器端会自动恢复旧版本；若自动恢复失败，旧版本仍保留在备份目录，可手动恢复。

## License

MIT

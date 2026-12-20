# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用，全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏工作室主壳 (`RootShellView`)** | 全应用唯一根级 `NavigationSplitView`（彻底告别嵌套双侧栏）+ 顶部居中悬浮 **Liquid Glass 模式切换胶囊**（iPadOS 26 `.glassEffect()`，iPadOS 17–18 `.regularMaterial` 优雅降级，并随宽度自动适配为标签胶囊 / 图标胶囊 / 下拉菜单），一键折叠侧栏即可享受 100% 全幅精读与图谱画布。 |
| **自适应工作室外观系统 (`EditorialTheme`)** | 支持 **跟随系统 / 柔白（Studio Light）/ 暖纸（Apple Books Paper）/ 墨夜（Deep Charcoal）** 四档表面主题，以层次化色调表面与 `0.5pt` Apple 细分割线替代笨重边框；内置 O(n) 缓存 `EditorialInlineText` 行内代码与加粗渲染及 Xcode 风格自适应浅/深色语法高亮 `CodePlateView`。 |
| **18 章精读专著 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics 生产工程模式** 的 18 章（84 节、54 题随堂测验、52 题精练习题）。原生工具栏集成章节大纲浮层、Apple Books 风格 `aA` 排版设置（主题 / 4 档字号 / 衬线与无衬线 / 680pt 专注与 780pt 舒展栏宽）、Apple Pencil 演算板与章节菜单。 |
| **归约步进工作室 (`Reduction Studio`)** | **14 套**可逐帧推演的 Call-by-Need 惰性求值与 Thunk 共享归约场景（28 变体、161 步），采用清晰的 3 层工作室排版：顶部大字号等式推演主舞台（`redex ⟹ contractum` 与堆状态徽章）→ 单行不换行步进控制栏与 GPU 缩放进度轨 → 宽屏双栏规则精讲与可跳转推演账本。 |
| **类型类图谱 & Typed Holes (`Typeclass Studio`)** | 全幅交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG 图谱（零重叠架构布局、单 `Canvas` 贝塞尔边、纯 GPU 缩放/拖拽、底部 Liquid Glass 浮动相机控制条）+ **原生 iPadOS `.inspector` 侧边检查器**（宽屏自动并排、窄屏折叠，完整展示多行代数定律、经典实例、超类/子类跳转与跨模块深链）+ **15 道交互式 Typed Holes 类型推导挑战**。 |
| **Hackage 速查 (`Hackage Explorer`)** | Apple Developer Documentation 风格全宽详情页，涵盖 **62 个**精选现代生产生态签名（`base`、`containers`、`text`、`bytestring`、`vector`、`mtl`、`stm`、`async`、`aeson`、`megaparsec`、`optics`、`servant`、`effectful`、`hedgehog` 等，附复杂度、示例与易错提示）+ 130ms 防抖后台预索引检索的 **13,336 条签名 / 1,500 包** 离线全量索引。 |
| **实战模式 (`FP Patterns`)** | **14 篇**生产级纯函数式架构模式速查，宽屏自动 50/50 并排呈现反模式 vs. 地道 Haskell 代码与问题/方案权衡（窄屏自动纵向堆叠），涵盖 Smart Constructors、Parse Don't Validate、ReaderT 架构、DList、Zipper、STM 事务、GADT 状态机与 CPS 去函数化。 |
| **概念卡片 (`Flashcards`)** | **54 张**覆盖全部 18 章的间隔复习记忆卡片，GPU 合成 3D 翻卡动效、全宽代码公式面板、键盘快捷键（`Space` 翻面、`←`/`→` 切卡、`1/2/3` 评分）与分章掌握度追踪。 |
| **Apple Pencil 推导演算板 (`PencilKit`)** | 按章节异步持久化的原生 `PKCanvasView` 手写演算板，规范管理单一 `PKToolPicker` 生命周期，支持空白 / 点阵 / 方格底纹、撤销重做与 PNG 导出。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口、自适应外观容器与硬件键盘命令
│   └── RootShellView.swift           # 唯一根级 NavigationSplitView、悬浮 Liquid Glass 模式胶囊与 Compact TabView
├── Theme/
│   ├── EditorialTheme.swift          # 自适应 Light / Paper / Dark 静态调色板、可调排版字体与动效曲线
│   └── EditorialComponents.swift     # 统一 StudioSidebar* 原生侧栏组件、O(n) EditorialInlineText、CodePlateView、PitfallCalloutView
├── Models/
│   ├── CurriculumModels.swift        # 全部 8 份离线课程、图谱与索引 JSON 的弹性 Codable 模型
│   └── AppStateStore.swift           # @Observable 全局状态、阅读偏好与防抖异步 UserDefaults 持久化
├── Services/
│   └── CurriculumRepository.swift    # 后台解码、O(1) 预索引字典与离线 Hackage 异步检索
├── Features/                         # 各业务模块（统一 Sidebar + Detail 架构：Reader, Reduction, Typeclass, Hackage, Mastery）
├── Resources/
│   └── Data/                         # 8 份离线课程、图谱、模式、闪卡与 Hackage 索引 JSON
├── Assets.xcassets/                  # 1024×1024 AppIcon 与 AccentColor
└── Info.plist                        # 多任务 Split View、Stage Manager 多窗口、全方向与指针支持
```

---

## 使用 Xcode 26.6 编译并部署到 iPad（iPadOS 17.0+）

本工程**零外部 Swift Package Manager 依赖**，可直接在离线 macOS 环境下通过 **Xcode 26.6** 快速编译并安装至实体 iPad（支持 iPadOS 17.0 及更高版本）。

### 1. 打开工程
```bash
open HaskellLearning.xcodeproj
```
> 若新增或移动了 `.swift` 文件，可运行 `python3 scripts/generate_xcodeproj.py` 自动重新同步 `HaskellLearning.xcodeproj`（自动保留已有 `DEVELOPMENT_TEAM`），随后运行 `python3 scripts/verify_swift_project.py` 进行全量静态审计。

### 2. 配置签名（Signing & Capabilities）
1. 在左侧项目导航器中选中根节点 **`HaskellLearning`** → 选择 Target **`HaskellLearning`** → 切换到 **Signing & Capabilities** 标签页。
2. 勾选 **Automatically manage signing**。
3. 在 **Team** 下拉菜单中选择个人 Apple ID 或 Apple Developer Team。
4. 若提示 Bundle Identifier 冲突，将 `com.michaelshu.haskelllearning.ipad` 修改为专属反向域名。

### 3. 开启 iPad 开发者模式并连接真机
1. 连接 iPad 至 Mac，并在 iPad 弹窗中轻点 **「信任此电脑」**。
2. 在 iPad 上打开 **设置 → 隐私与安全性 → 开发者模式** 并重启设备。
3. 在 Xcode 顶部设备选择器中选中 iPad，按 **`Cmd + R`** 编译运行。

### 4. 构建配置说明
- **Xcode 版本**: 26.6（`LastUpgradeCheck = 2660`）
- **最低系统版本**: `IPHONEOS_DEPLOYMENT_TARGET = 17.0`
- **设备形态**: `TARGETED_DEVICE_FAMILY = "2"`（原生 iPad 体验）
- **Swift 语言模式**: `SWIFT_VERSION = 5.0`（完整启用 `@Observable` 与 Swift Concurrency）

---

## iPadOS HIG 适配与硬件键盘快捷键

- **自适应多任务**：Regular 宽度（全屏、Split View、Stage Manager）采用统一原生 `.listStyle(.sidebar)` `NavigationSplitView` + 悬浮模式胶囊；Compact 宽度（Slide Over & 1/3 Split View）无缝切换为底部 4-Tab `TabView` 与原生目录弹层。
- **多窗口**：支持 Stage Manager 自由缩放与独立章节精读窗口并排对照。
- **指针与辅助功能**：全组件支持 `.hoverEffect(.highlight)`、右键 `.contextMenu`、跨应用 `.draggable`、Dynamic Type、VoiceOver、Increase Contrast、Bold Text 与 Reduce Motion。

长按外接键盘 **`Cmd (⌘)`** 即可呼出 iPadOS 原生快捷键浮层：

| 快捷键 | 功能说明 |
| :--- | :--- |
| `⌘ + 1` ~ `⌘ + 6` | 在 6 个核心工作区之间瞬时切换（精读 / 归约步进 / 类型类图谱 / Hackage 速查 / 实战模式 / 概念卡片） |
| `⌘ + [` / `⌘ + ]` | 切换至上一章 / 下一章精读 |
| `⌘ + T` | 在 **跟随系统 / 柔白 / 暖纸 / 墨夜** 外观主题间循环切换 |
| `⌘ + ⇧ + P` | 打开 / 关闭当前章节的 Apple Pencil 推导演算板 |
| `⌘ + ⇧ + O` | 在独立窗口中并排打开当前精读章节 |

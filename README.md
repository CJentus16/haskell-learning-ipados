# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用，全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏工作室主壳与触控 HUD (`RootShellView`)** | 全应用唯一根级 `NavigationSplitView`（彻底告别嵌套双侧栏）+ 顶部居中悬浮 **Liquid Glass 模式切换胶囊**（`matchedGeometryEffect` 弹簧滑移指示块 + `.symbolEffect(.bounce.up.byLayer)` 微弹反馈，iPadOS 26 `.glassEffect()`，iPadOS 17–18 `.regularMaterial` 优雅降级，并随宽度自动适配为标签胶囊 / 图标胶囊 / 下拉菜单）与柔和工作区淡入切换。主工作区内置非阻塞底部悬浮 **Raycast 质感 HUD 提示胶囊 (`StudioHudToastView`)**（`.symbolEffect(.bounce.up)` + `hudPop` 弹簧动效）与轻量原生 **`StudioHaptics`** 触觉引擎，对主题/字号切换、专注阅读、收藏书签、书摘高亮与 `+XP` 成就提供即时而不打断心流的触控反馈。 |
| **2+1 极简建筑色彩体系、静谧三色语法与世界级动效 (`StudioShaders.metal`, `EditorialTheme`, `EditorialComponents`)** | 严格遵循 Dieter Rams / Linear / Apple Studio **2+1 色彩克制哲学**：92% 纯粹建筑中性色（`柔白` `#FAF9F6` / `#F2F1EC` 与 `墨夜` `#0B0D11` / `#0E1117`）+ 唯一标志性 **Studio Indigo** 主强调色（`#2B4ACB` / `#7C9BFF`）+ 仅用于语义功能的低饱和 **Sage 鼠尾草绿**（`#1B7A5E` / `#3DC295`）与 **Rose-Terracotta 陶玫红**（`#BE443D` / `#E37079`），配合零反光纯哑光 `[[ stitchable ]]` Metal 着色器（`studioPaperGrain` / `architecturalField`）。全新 **Quiet 3-Tone Editorial Monograph Haskell 语法高亮 (`EditorialSyntaxPalette` / `HaskellSyntaxHighlighter`)** 告别 6 色彩虹喧嚣，由 Indigo 关键字、冷青灰类型、暖赭石字面量构成（与归约实验室 1:1 同步，全部 token 严格满足 WCAG ≥5.0:1）。统一 **`EditorialMotion`** 弹簧物理体系新增 GPU 合成、自动适配 Reduce Motion 的 **`StudioArchitecturalSettle`**（`.studioArchitecturalSettle`，章节/模式/词条切换轻量落位）与 **`StudioDirectionalSlideTransition`**（`.studioDirectionalSlide`，步进前后方向滑移），协同 **`StudioSlidingSegmentedControl`**、**`StudioSidebarFilterStrip`**、`StudioSidebarRow` 与 `StudioAppearanceButton`（双主题 + `A- / 标准 / A+` 全局字号）驱动全应用 60/120fps 顺滑体验。 |
| **18 章沉浸式精读专著与穿插检查点 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics 生产工程模式** 的 18 章（84 节、54 题随堂测验、52 题精练习题；全部 9 份离线课程数据集均经过 GHC 9.10 / `base 4.20` 数学法则、类型签名、预期输出与 Swift `JSONDecoder` 全量技术审计）。融合 **Apple Books** 阅读体验（一键专注阅读模式平滑隐藏侧栏、篇章开篇弹簧垂落朱红丝带书签、由隔离 `ReaderScrollState` 驱动的 120fps 底部悬浮阅读定位胶囊 `AppleBooksReadingFolioPill` 实时滚变当前节次与剩余阅读时长并支持轻点弹出分段跳转浮层、以及要点与引言的暖琥珀书摘高亮）与 **Brilliant.org** 主动学习理念（第 2 节后即刻穿插首道随堂检查点，支持温和抖动 + 苏格拉底引导提示、`+20 XP` 奖励与侧栏 5 阶段学习动量路径卡片）；配套章节内嵌默认静止的 **`EditorialConceptMediaCard`**（Manim 720p 短片按需点播播放 + 零空闲 `TimelineView` 的自研原生 Lottie 交互图解），并在第 06 / 07 / 11 / 12 / 13 章内置后台预计算的静谧单色 **`MonographPlaygroundBridgeView`** 实验桥接卡，一键直达对应交互工坊。 |
| **归约步进、Reduct 渐进抽象与 3 座纯函数交互工坊 (`Reduction Studio` & `InteractivePlaygroundsView`)** | 侧栏通过滑移胶囊无缝切换 **`等式归约` \| `交互工坊`** 两大核心模式。**等式归约模式**内置 **14 套**可逐帧推演的 Call-by-Need 惰性求值与 Thunk 共享归约场景（28 变体、159 步），融合 **Reduct 渐进抽象渐隐（`图形块` ⇄ `混合` ⇄ `纯代码`）** 与 **Alligator Eggs 视觉作用域块**（`let ... in` / `λx →` 几何变量徽章、虚线 `THUNK` 胶囊与可直接轻点触发下一步 β-归约的活跃 Redex 胶囊），同时完整保留 `观察推演` \| `预测挑战`（`+15 XP`）与按需展开的 Manim/Lottie 抽屉。**交互工坊模式**集成 3 座严格遵循 2+1 极简建筑美学的触控式纯函数交互仪器（达成挑战奖励 `+25 XP`）：① **`Cube Composer`**（5 关递进式高阶函数流水线拼装，几何序列瓷砖实时展示每阶中间状态并与右向左 `(.)` Haskell 表达式 1:1 映射）；② **`Enso Dataflow`**（4 节点 `Maybe` / `Either` 类型自适应数据流图与单 `Canvas` 贝塞尔连线，节点下方实时呈现求值预览并可视化除零短路传播）；③ **`Strudel Rhythm`**（OP-1 建筑感 16 步周期环 + 双周期对比矩阵，组合 `fast 2` / `rev` / `every 2 rev` / `euclid 5 16` 纯函数变换，内置默认严格静音、零外部音频资产的纯 Swift `AVAudioEngine` 合成打击乐引擎 `StudioRhythmAudioEngine`）。 |
| **单画布 120fps 类型类图谱、GeckoGraph 类型图式 & 0ms Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG，采用 **单一 GPU 加速 `Animatable` `Canvas` 矢量引擎 (`TypeclassUnifiedGraphCanvas`)**（实时视口坐标矢量绘制，缩放至 240% 仍保持 Retina 级锐利；O(1) `SpatialTapGesture` 精准点选/双击展开专著抽屉/空白双击回中；完整保留 1:1 跟手拖拽、双指锚点缩放与阻尼惯性滑行）。全新融入 **GeckoGraph (2024) 视觉类型语言 (`GeckoTypeSignatureDiagram`)**：在空间专著抽屉（`核心类定义` 上方）与 **0ms 瞬切 15 道 Typed Holes 推导台** 中，以纯单色几何身份徽章（`● a` / `◆ b` / `▲ c` / `■ r`）、容器胶囊框、柯里化箭头链、高阶函数嵌套槽与虚线空洞 `_`（合一瞬间弹合为鼠尾草绿）直观呈现多态与函数阶数。 |
| **Hackage 速查 (`Hackage Explorer`)** | 纯哑光雕塑感类型签名主舞台（`StudioCanvasBackdrop`，零反光遮挡），配备滑移式 `StudioSlidingSegmentedControl` 范围切换（`精选 / 全量 / 生态包`）与结果数滚变动效，涵盖 **62 个**精选现代生产生态签名（`base`、`containers`、`text`、`bytestring`、`vector`、`mtl`、`stm`、`async`、`aeson`、`megaparsec`、`optics`、`servant`、`effectful`、`hedgehog` 等，附复杂度、示例与易错提示）+ 130ms 防抖后台预索引检索的 **13,336 条签名 / 1,500 包** 离线全量索引，并结合 `StudioHaptics` 与 HUD 反馈提升触控检索手感。 |
| **实战模式 (`FP Patterns`)** | **14 篇**生产级纯函数式架构模式速查，克制单色元数据与专著大序号开篇 + 宽屏（`>= 980pt`）并排 / 竖屏全宽堆叠的雕塑感 **反模式（低饱和陶玫 `#171214` / `#E37079`）vs. 地道写法（低饱和鼠尾草 `#101816` / `#3DC295`）** 代码对照板（静谧三色语法高亮 + 行号边栏 + `.studioArchitecturalSettle` 切换落位），搭配双栏 `工程痛点` / `解法原理` 剖析面板，涵盖 Smart Constructors、Parse Don't Validate、ReaderT 架构、DList、Zipper、STM 事务、GADT 状态机与 CPS 去函数化。 |
| **概念卡片与极简 4 主题浮层 (`Flashcards`)** | **54 张**覆盖全部 18 章的纯触控间隔复习记忆卡片，配备极简 Apple 风格 **4 套精选哑光纸卡主题浮层 (`FlashcardPresetPopover`)**（`典籍素笺 / 墨曜黑金 / 靛蓝星辰 / 暖陶手稿`，零冗余选项、零反光折射，每套自动融合和谐字族、20pt 优雅圆角与双主题 WCAG ≥4.5:1 对比度）。卡片背面内置缓存式 **`FlashcardAnswerParser`**，自动将连续 Haskell 类型签名拆分为清晰的语法高亮垂直签名列表，再以舒展中文排版呈现原理解析，彻底提升阅读扫描效率；三区定高舞台 + 正反面独立内滚架构确保全字号 0px 底部遮挡，融合 **3D 实体叠卡景深**、跟手拖拽浮升与 `96pt` 触觉卡点、加权 3D 书页翻转、数字滚变计数与 `+10 XP` 掌握 HUD 激励。 |
| **Apple Pencil 推导演算板 (`PencilKit`)** | 按章节异步持久化的原生 `PKCanvasView` 手写演算板，规范管理单一 `PKToolPicker` 生命周期，配备滑移式 `StudioSlidingSegmentedControl` 纸面底纹切换（`空白 / 点阵 / 方格`）、图标替换动效笔刷切换、撤销重做与 PNG 导出。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口与自适应外观容器
│   └── RootShellView.swift           # 唯一根级 NavigationSplitView、悬浮 Liquid Glass 模式胶囊、工作区 HUD 浮层与 Compact TabView
├── Shaders/
│   └── StudioShaders.metal           # 自定义纯哑光 iOS 17+ [[ stitchable ]] Metal 着色器（纸纹、建筑平直洗染）
├── LottieEngine/
│   ├── LottieModel.swift             # 零第三方依赖轻量 Lottie JSON 模型与异步缓存
│   ├── LottieEvaluator.swift         # 双主题自适应 Canvas 矢量路径求值器
│   └── LottiePlayerView.swift        # 暂停态零 TimelineView、自动离屏暂停的原生 Lottie 视图
├── Theme/
│   ├── EditorialTheme.swift          # 2+1 极简双主题调色板、4 套 FlashcardSurfacePreset、全局 studioFontScale 与弹簧动效体系
│   └── EditorialComponents.swift     # 哑光 Metal 表面、Quiet 3-Tone 语法高亮、StudioArchitecturalSettle / StudioDirectionalSlideTransition 与共享控件
├── Models/
│   ├── CurriculumModels.swift        # 全部 9 份离线 JSON 模型、PrecomputedTypeclassLayout 与 PreparedTypedHole 预渲染缓存模型
│   └── AppStateStore.swift           # @Observable 全局状态、学习动量（XP/连胜/保护/检查点）、4 套卡片主题与异步持久化
├── Services/
│   └── CurriculumRepository.swift    # 后台解码、O(1) 预索引字典、预热 Typed Holes 与离线 Hackage 异步检索
├── Features/                         # 各业务模块（统一 Sidebar + Detail 架构：Reader, Reduction, Typeclass, Hackage, Mastery）
├── Resources/
│   ├── Data/                         # 9 份经 GHC 9.10 全量技术审计的离线课程、图谱、模式、闪卡、动效清单与 Hackage 索引 JSON
│   ├── Lottie/                       # 7 份矢量概念交互图解 Lottie JSON
│   └── Media/                        # 3 部离线 Manim 高清概念短片 MP4（Fold / Monad / Zipper）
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
> 若新增或移动了 `.swift` 或 `.metal` 文件，可运行 `python3 scripts/generate_xcodeproj.py` 自动重新同步 `HaskellLearning.xcodeproj`（自动保留已有 `DEVELOPMENT_TEAM`），随后运行 `python3 scripts/verify_swift_project.py` 进行全量静态审计。

### 2. 配置签名（Signing & Capabilities）
1. 在左侧项目导航器中选中根节点 **`HaskellLearning`** → 选择 Target **`HaskellLearning`** → 切换到 **Signing & Capabilities** 标签页。
2. 勾选 **Automatically manage signing**。
3. 在 **Team** 下拉菜单中选择个人 Apple ID 或 Apple Developer Team。
4. 若提示 Bundle Identifier 冲突，将 `com.michaelshu.haskelllearning.ipad` 修改为专属反向域名。

### 3. 开启 iPad 开发者模式并连接真机
1. 连接 iPad 至 Mac，并在 iPad 弹窗中轻点 **「信任此电脑」**。
2. 在 iPad 上打开 **设置 → 隐私与安全性 → 开发者模式** 并重启设备。
3. 在 Xcode 顶部设备选择器中选中 iPad，点击工具栏 **Run** 按钮编译运行。

### 4. 构建配置说明
- **Xcode 版本**: 26.6（`LastUpgradeCheck = 2660`）
- **最低系统版本**: `IPHONEOS_DEPLOYMENT_TARGET = 17.0`
- **设备形态**: `TARGETED_DEVICE_FAMILY = "2"`（原生 iPad 体验）
- **Swift 语言模式**: `SWIFT_VERSION = 5.0`（完整启用 `@Observable` 与 Swift Concurrency）

---

## iPadOS 触控优先 HIG 适配

- **自适应多任务**：Regular 宽度（全屏、Split View、Stage Manager）采用统一原生 `.listStyle(.sidebar)` `NavigationSplitView` + 悬浮模式胶囊；Compact 宽度（Slide Over & 1/3 Split View）无缝切换为底部 4-Tab `TabView` 与原生目录弹层。
- **纯触控直觉交互**：所有交互按钮遵循 `≥44pt` 触控热区，配备 `StudioHaptics` 细腻触觉反馈与非阻塞底部悬浮 `StudioHudToastView`；支持阅读专注模式一键切换、开篇丝带书签轻点收藏、底部阅读胶囊弹出式章节导航、卡片手势左右轻扫切卡与图谱双指锚点缩放拖拽。
- **多窗口**：支持 Stage Manager 自由缩放与独立章节精读窗口并排对照。
- **指针与辅助功能**：全组件支持 `.hoverEffect(.highlight)`、长按 `.contextMenu`、跨应用 `.draggable`、Dynamic Type、VoiceOver、Increase Contrast、Bold Text 与 Reduce Motion（自动关闭弹簧抖动与位移过渡）。

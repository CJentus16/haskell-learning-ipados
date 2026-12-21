# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用，全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏工作室主壳与触控 HUD (`RootShellView`)** | 全应用唯一根级 `NavigationSplitView`（彻底告别嵌套双侧栏）+ 顶部居中悬浮 **Liquid Glass 模式切换胶囊**（`matchedGeometryEffect` 弹簧滑移指示块 + `.symbolEffect(.bounce.up.byLayer)` 微弹反馈，iPadOS 26 `.glassEffect()`，iPadOS 17–18 `.regularMaterial` 优雅降级，并随宽度自动适配为标签胶囊 / 图标胶囊 / 下拉菜单）。采用**解耦式零闪退模式切换架构**（胶囊局部 120fps 滑移与非动画结构切换事务彻底分离，消除 iPadOS 17–26 `NavigationSplitView` / `.searchable` / `.toolbar` 并发差量冲突）。主工作区内置非阻塞底部悬浮 **Raycast 质感 HUD 提示胶囊 (`StudioHudToastView`)**（`.symbolEffect(.bounce.up)` + `hudPop` 弹簧动效）与轻量原生 **`StudioHaptics`** 触觉引擎，对主题/字号切换、专注阅读、收藏书签、书摘高亮与 `+XP` 成就提供即时而不打断心流的触控反馈。 |
| **2+1 极简建筑色彩体系、静谧三色语法与世界级动效 (`StudioShaders.metal`, `EditorialTheme`, `EditorialComponents`)** | 严格遵循 Dieter Rams / Linear / Apple Studio **2+1 色彩克制哲学**：92% 纯粹建筑中性色（`柔白` `#FAF9F6` / `#F2F1EC` 与 `墨夜` `#0B0D11` / `#0E1117`）+ 唯一标志性 **Studio Indigo** 主强调色（`#2B4ACB` / `#7C9BFF`）+ 仅用于语义功能的低饱和 **Sage 鼠尾草绿**（`#1B7A5E` / `#3DC295`）与 **Rose-Terracotta 陶玫红**（`#BE443D` / `#E37079`），配合零反光纯哑光 `[[ stitchable ]]` Metal 着色器（`studioPaperGrain` / `architecturalField`）。**Quiet 3-Tone Editorial Monograph Haskell 语法高亮 (`EditorialSyntaxPalette` / `HaskellSyntaxHighlighter`)** 告别 6 色彩虹喧嚣（全部 token ≥5.0:1 WCAG），正文内联代码升级为 **Stripe Press / Apple Swift Book 精装无框排版**（零灰框干扰、精调光学墨色 `#1E3578` / `#B8CCF8` 与智能微发距）。统一 **`EditorialMotion`** 弹簧物理体系协同 **`StudioArchitecturalSettle`**、**`StudioDirectionalSlideTransition`**、**`StudioSlidingSegmentedControl`**、零截断 iPad 侧栏行 `StudioSidebarRow` 与 `StudioAppearanceButton`（双主题 + `A- / 标准 / A+` 全局字号）驱动全应用 60/120fps 顺滑体验。 |
| **20 章 120fps 精读专著、1080p 三幕视频与自定义 Lottie 切换动效 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics** 以及压轴 **第 19 章（Free Monad、Tagless Final 与现代效应架构 `effectful`/`Bluefin`）** 与 **第 20 章（GHC 编译管线实战：Core、STG、`foldr`/`build` 列表融合与性能剖析）** 的 **20 章**完整专著（92 节、60 题随堂测验、58 题精练习题；全部 9 份离线数据集经 GHC 9.10 与 Swift `JSONDecoder` 全量验证）。采用**扁平化 120fps 快速滚动架构**（推导步骤原子化虚拟渲染、按需水平滚动、延迟挂载 `UITextView` 笔记区、24 章 LRU 缓存与邻章后台预热），冷切章节时呈现专属 60fps 矢量书法 **`chapter_loading_lambda.json`** 自定义 Lottie 加载动效（零传统旋转菊花）。配套默认静止的 **`EditorialConceptMediaCard`**（内置 3 部全新重制的 **1080p 中文三幕配字教学短片** `fold_reduction` / `functor_applicative_monad` / `zipper_navigation`，下方附开放式细线 **「看懂要点」** 与支持 4Hz 同步高亮及一键跳转的 **「分幕文字讲解」** + 7 份交互 Lottie 图解）及第 06 / 07 / 11 / 12 / 13 章内置的 **`MonographPlaygroundBridgeView`** 交互工坊桥接卡。 |
| **归约步进、Reduct 渐进抽象与 3 座 120fps 纯函数交互工坊 (`Reduction Studio` & `InteractivePlaygroundsView`)** | 侧栏通过滑移胶囊无缝切换 **`等式归约` \| `交互工坊`** 两大核心模式（全侧栏 5 分类等宽筛选与 18 场景精炼双语标签零截断）。**等式归约模式**内置 **18 套**可逐帧推演的 Call-by-Need / 融合 / 效应 / CPS 归约场景（36 变体、198 步，涵盖 `foldr/build` 融合、`Either` 铁路短路、`Reader` 环境传递与 CPS 续延树求和），以克制内联 **Variant 下拉菜单胶囊** + 微型 `Reduct` 渐隐切换（`图形块` ⇄ `混合` ⇄ `纯代码`）+ 开放式画布与 **iPad 横屏双栏工作台（`>= 920pt`）** 消除嵌套卡片堆叠，完整支持 Alligator Eggs 可轻点 Redex 作用域块、`观察推演` \| `预测挑战`（`+15 XP`）与概念短片/Lottie 抽屉。**交互工坊模式**集成 3 座遵循 2+1 极简建筑美学与横屏双栏开放布局的 120fps 触控纯函数仪器（达成挑战奖励 `+25 XP`）：① **`Cube Composer`**（5 关递进式高阶函数流水线拼装、`matchedGeometryEffect` 令牌弹簧飞跃、单次级联箭头脉冲与过关鼠尾草双回声绽放）；② **`Enso Dataflow`**（自研硬件级精密推子 **`StudioPrecisionScrubber`** + 单 `Canvas` 顺序贝塞尔连线彗星流光与「短路跳过」视觉编排，横屏展开为 1×4 水平数据流直观演示 `Maybe`/`Either` 除零短路）；③ **`Strudel Rhythm`**（精简为单一标志性 **16 步径向罗盘节拍环**，隔离叶节点 `StrudelPlaybackState` 锁定 120fps 滚动，支持点按 16 根辐条与 `C1/C2` 切换、彗星扫弧波纹及 `fast 2` / `rev` / `every 2 rev` / `euclid 5 16` 纯函数变换，内置默认严格静音的纯 Swift `AVAudioEngine` 合成引擎 `StudioRhythmAudioEngine`）。 |
| **单画布 120fps 类型类图谱、GeckoGraph 类型图式 & 0ms Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG，采用 **单一 GPU 加速 `Animatable` `Canvas` 矢量引擎 (`TypeclassUnifiedGraphCanvas`)**（全链路 `isFinite`/缩放/网格上限防崩溃加固，彻底杜绝真机 NaN 陷阱与 Jetsam OOM，单层宽度路由浮岛避免多玻璃克隆；缩放至 240% 仍保持 Retina 级锐利；O(1) `SpatialTapGesture` 精准点选/双击展开专著抽屉/空白双击回中；1:1 跟手拖拽、双指锚点缩放与阻尼惯性滑行）。融入 **GeckoGraph (2024) 视觉类型语言 (`GeckoTypeSignatureDiagram`)** 与开放式细线画布 **0ms 瞬切 20 道 Typed Holes 推导台**（覆盖 `MonadState` / `MonadError` / `Profunctor` / `Arrow` / `Traversable` 等，iPad 横屏 `>= 940pt` 自动双栏排布，侧栏全 20 题零截断），以纯单色几何身份徽章、容器胶囊框、柯里化箭头链与虚线空洞 `_` 直观呈现多态与合一推导。 |
| **Hackage 速查 (`Hackage Explorer`)** | 纯哑光雕塑感类型签名主舞台（`StudioCanvasBackdrop`，零反光遮挡），配备滑移式 `StudioSlidingSegmentedControl` 范围切换（`精选 / 全量 / 生态包`）与结果数滚变动效，涵盖 **62 个**精选现代生产生态签名（`base`、`containers`、`text`、`bytestring`、`vector`、`mtl`、`stm`、`async`、`aeson`、`megaparsec`、`optics`、`servant`、`effectful`、`hedgehog` 等，附复杂度、示例与易错提示）+ 130ms 防抖后台预索引检索的 **13,336 条签名 / 1,500 包** 离线全量索引，并结合 `StudioHaptics` 与 HUD 反馈提升触控检索手感。 |
| **实战模式 (`FP Patterns`)** | **18 篇**生产级纯函数式架构模式速查（新增 `Tagless Final` 无标签终态代数、`bracket`/`MonadUnliftIO` 异常安全资源管理、`Data.Vector` 流融合拆箱零分配与 `HKD` 高阶类型数据），克制单色元数据与专著大序号开篇 + 宽屏（`>= 980pt`）并排 / 竖屏全宽堆叠的雕塑感 **反模式（低饱和陶玫 `#171214` / `#E37079`）vs. 地道写法（低饱和鼠尾草 `#101816` / `#3DC295`）** 代码对照板（静谧三色语法高亮 + 行号边栏 + `.studioArchitecturalSettle` 切换落位），搭配双栏 `工程痛点` / `解法原理` 剖析面板。 |
| **概念卡片与极简 4 主题浮层 (`Flashcards`)** | **64 张**覆盖全部 20 章（含 Free/Tagless Final、GHC Core/STG、列表融合、`UNPACK`/`StrictData`、`Coercible`、HKD 与 `+RTS -s` 性能剖析）的纯触控间隔复习记忆卡片，配备极简 Apple 风格 **4 套精选哑光纸卡主题浮层 (`FlashcardPresetPopover`)**（`典籍素笺 / 墨曜黑金 / 靛蓝星辰 / 暖陶手稿`，零冗余选项、零反光折射，兼容 iPadOS 17–26 SF Symbol 与独立工具栏项）。卡片背面内置缓存式 **`FlashcardAnswerParser`** 与无框精装内联代码，纯只读 `GeometryReader` 三区定高舞台（零 `@State` 布局递归）+ 首帧同步侧栏分组确保全字号 0px 底部遮挡与零闪退，融合 **3D 实体叠卡景深**、跟手拖拽浮升与 `96pt` 触觉卡点、加权 3D 书页翻转、数字滚变计数与 `+10 XP` 掌握 HUD 激励。 |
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
│   ├── Lottie/                       # 8 份矢量概念交互图解与自定义章节加载动效 Lottie JSON（含 chapter_loading_lambda.json）
│   └── Media/                        # 3 部离线 1080p 中文三幕教学概念短片 MP4（Fold / Monad / Zipper）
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

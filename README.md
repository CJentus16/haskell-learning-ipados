# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用（含原生 **WidgetKit 桌面小组件扩展**），全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏 5 模式 120fps 液态切换、并行双阶段冷启动与零泄漏 Keep-Alive 主壳 (`RootShellView`, `HaskellLearningApp`, `AppStateStore`, `CurriculumRepository`)** | 全应用唯一根级 `NavigationSplitView` + 顶部居中 **120fps 液态弹性模式切换胶囊**（`精读 \| 归约 \| 图谱 \| Hackage \| 模式`，零 `matchedGeometryEffect` / `GeometryReader` / `PreferenceKey` 与零 `ViewThatFits`；纯 GPU `Animatable` `LiquidPillThumb` 搭载 `.onGeometryChange` `≥1pt` 防抖测量、点击/1:1 手指搓动液态拉伸 `scaleX` 至 `1.15` / `scaleY` `0.93` 与逐档 `StudioHaptics` 触觉刻度；iPadOS 26 `.glassEffect(.regular.interactive())`，iPadOS 17–18 `.regularMaterial` 降级）。采用**并行 `async let` 双阶段 `.mappedIfSafe` 冷启动 + 零 Diff Keep-Alive 单着色器架构**：首阶段并发解码精读核心数据集秒出首帧，次阶段后台并发解码图谱与模式，仅针对当前字号预热 Typed Holes 并将 2.7 MB `hackage_index.json` 延后至闲置 `>2.5s` 或首次进入 Hackage 解码（物理内存降至 **116 MB**、闲置 CPU **0.0%**）；通过静态 `owningWorkspaceMode` 与零布局 `WorkspaceActiveModeGuard` 彻底消除隐藏标签页 `AVPlayer`/`Lottie` 后台泄漏，配合专注模式 `isStudioSidebarVisible` 休眠、非活跃侧栏 `UITextField` 无障碍隔离、Compact 全模式目录弹层自动收起、全路由 `haskelllearning://` 深度链接（`chapter[/section]`、`reduction`、`typeclass`、`typedhole`、`hackage`、`pattern`）、`scenePhase != .active` 同步落盘 `flushPendingSaves()` 与 `project.yml` Widget 扩展同步。 |
| **2+1 极简建筑色彩、120fps 纯 GPU 液态子标签原语与零卡顿冰晶像素彩蛋 (`StudioShaders.metal`, `EditorialTheme`, `EditorialComponents`)** | 严格遵循 Dieter Rams / Linear / Apple Studio **2+1 色彩克制哲学**：92% 纯粹建筑中性色（`柔白` `#FAF9F6` / `#F2F1EC` 与 `墨夜` `#0B0D11` / `#0E1117`）+ 唯一标志性 **Studio Indigo** 主强调色（`#2B4ACB` / `#7C9BFF`）+ 低饱和功能语义色，配合零反光纯哑光 `[[ stitchable ]]` Metal 着色器（`studioPaperGrain` / `architecturalField`）。新增零 `matchedGeometryEffect` 的 **120fps 纯 GPU 液态弹性子标签原语**：**`StudioLiquidSegmentedControl`**（`Animatable` 弹性胶囊滑块、支持点击飞行与 1:1 手指搓动边缘阻尼及逐档触觉刻度、非动画 `Transaction` 派发彻底解耦下游 `List`/详情切换）与 **`StudioLiquidFilterChipBar`**（`.onGeometryChange` 防抖测量、单 GPU `Animatable` 滑动胶囊、`22pt` 尾端渐隐遮罩与零 `.numericText()` 重排）。**动态主题无关 `AttributedString` 引擎**（有界 FIFO 缓存与瞬态编辑 `bypassCache` 保护、移除滚动代码板离屏阴影）叠加原生圆形 Liquid Glass **`设置` 浮层 (`StudioAppearanceButton` / `StudioAppearancePopover`)** 与 GPU 硬件窗口交叉溶解（`StudioWindowTransition`）。全 5 大侧栏置顶轻量搜索框 **`StudioSidebarSearchField`** + `.buttonStyle(.plain)` 零缩放列表行，内置 **零卡顿打断的半透明磨砂冰晶 32-Bit 像素剧情彩蛋 (`StudioPixelSearchEasterEgg`, `60fps`)**：全程移除实时 `UITextField` 动态 `.blur`，改以静态预烘焙 `.drawingGroup()` 磨砂冰雾与柔和透明度透出提示语，全部 **117 组 46 色 Sel-Out 精灵与冰面倒影预烘焙为最近邻 `CGImage` 缓存**，静置 **45 秒**后无缝轮换 **4 部 22 秒冬日短片**（`hockey` / `skiing` / `fishing` / `snowman`，全循环 `88.0s`），悬停/点击/聚焦/输入时 **Frame 0 即刻冻结 `TimelineView` 并以 150ms 纯 GPU `.compositingGroup()` 透明度融散、180ms 键盘稳定后卸载**（零掉帧、零漏键，侧栏折叠或后台时 0.0% CPU）。 |
| **20 章 120fps 精读专著、内容锚定涂鸦、书摘笔记索引与极简双按钮顶栏 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics**、**第 19 章（Free Monad、Tagless Final 与现代效应架构 `effectful`/`Bluefin`）** 与 **第 20 章（GHC 编译管线实战：Core、STG、`foldr`/`build` 列表融合与性能剖析）** 的 **20 章**完整专著（92 节、60 题随堂测验、58 题精练习题；全部 9 份离线数据集经 GHC 9.10 与 Swift `JSONDecoder` 全量验证）。顶栏右上角严格保持原生 iPadOS 26 圆形 Liquid Glass **双纯图标按钮（`pencil.tip` 涂鸦 + `gearshape` 设置）**，进入涂鸦自动收起搜索键盘，支持**内容锚定 120fps 页面直接涂鸦**（`ReaderPersistedInkLayer` 缓存文档坐标 `Path` 并将 Apple Pencil 压感笔画量化为 5 档线宽批绘制，零逐帧路径分配、暴露 **Undo / Redo** 按钮、2 套自适应墨色 + 250ms 防抖 `ColorPicker` 持久化）。底部进度胶囊内嵌 **`目录 \| 书摘与笔记`** 索引视图，持久化章节上次阅读小节与 **`核心收获自检`** 勾选状态，并打通精选 Hackage ID、代码板 `λ 类型查询` 与 `relatedLab` 交互工坊精准跳转；独立多窗口阅读器同步支持 20 章与外观设置；精选保留第 06/11/14 章 3 部 36 秒 1080p 中文三幕概念精讲短片。 |
| **每日概念桌面小组件 — 小 / 中 / 大三尺寸 (`HaskellLearningWidgetExtension`)** | 概念闪卡功能专属升格为原生 **iPadOS WidgetKit 桌面小组件扩展**（`com.michaelshu.haskelllearning.ipad.DailyCardWidget`），直接打包全部 **64 张**核心概念卡片（`flashcards.json`）。内置确定性互质步长轮换引擎 **`DailyCardStore`**（`stride = 23`, `gcd(23, 64) == 1`，以本地时区 `startOfDay` 计算日序），数学保证任意相邻两天卡片严格不同且不重复章节、任意连续 64 天完整遍历全部 64 个概念零重复，配合本地午夜 `TimelineProvider` 自动刷新（`.after(tomorrowMidnight)`）。完整适配 **小（`.systemSmall`）+ 中（`.systemMedium`）+ 大（`.systemLarge`）** 三种版式与 `柔白`/`墨夜` 及 Liquid Glass 渲染模式，轻点卡片通过 `haskelllearning://chapter/<id>` 直达主应用对应章节精读。 |
| **归约步进、零阻塞 CoreAudio DSP 与 4 座 120fps 纯函数交互工坊 (`Reduction Studio` & `InteractivePlaygroundsView`)** | 侧栏与主舞台全面升级 **120fps 纯 GPU 液态子标签与 Keep-Alive 跨子页交叉淡入**（零 `matchedGeometryEffect`）：顶部固定 `StudioSidebarSearchField` + **`StudioLiquidSegmentedControl`** 搓动/点击切换 **`等式归约` \| `交互工坊`**、**`StudioLiquidFilterChipBar`** 5 分类 O(1) 筛选，双侧栏与双详情窗常驻 Keep-Alive `ZStack`（450ms 静默预热工坊、0.15s/0.16s 纯 GPU 透明度+微缩放交叉切换且切离即刻暂停视频/音频/自动步进）。**等式归约模式**内置 **18 套** Call-by-Need / 融合 / 效应 / CPS 归约场景（36 变体、198 步），配内联 **Variant 下拉菜单**、零 `AnyView` 递归结构视图与 **`StudioLiquidSegmentedControl`** 驱动的 `Reduct` 渐隐切换（`图形块` ⇄ `混合` ⇄ `纯代码`）及 `观察推演` \| `预测挑战`、自适应不裁切的双栏/单栏工作台（修复专注阅读切换后宽屏溢出，展开 `原理动态演示` 抽屉仍保持 **0.0pt 零拉伸**）。**交互工坊模式**集成 **4 座** 120fps 纯函数仪器：① **`Cube Composer`**（5 关高阶函数流水线）；② **`Enso Dataflow`**（精密推子、单 `Canvas` 彗星流光，严格遵循 Haskell 负数括号语法 `Just (-6)` / `Right (-6)` 与向下取整 `div` 语义）；③ **`Strudel Rhythm`**（16 步径向罗盘节拍环）；④ **`Strudel Studio`**（5 乐器 4 小节实时复音纯函数编曲台，支持 400ms 防抖本地草稿持久化与默认示范曲一键还原）。实时音频引擎全面采用 **非阻塞 `withLockIfAvailable` + 预分配事件缓冲 + 预计算乘法衰减包络 + 离主线程串行 `AVAudioEngine` 启动**，零主线程卡顿与零 CoreAudio 优先级反转。 |
| **单画布 120fps 类型类图谱、GeckoGraph 与持久化 Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG，全面采用 **`StudioLiquidSegmentedControl`**（`代数图谱` \| `Typed Holes`）+ **`StudioLiquidFilterChipBar`**（O(1) 簇筛选与延迟相机适配）+ **侧栏与详情双 Keep-Alive `ZStack` 纯 GPU 交叉淡入**（进入 450ms 后离主线程静默预热全部 20 题 `PreparedTypedHole`、全 24 节点边路径批次与专著语法高亮，零闪白、零重建卡顿、跨模块跳链前自动收起键盘零 SwiftUI 警告）。**Wave 22 零卡顿 120fps 左侧边栏点选与相机架构**：侧栏以 **预计算 O(1) 邻接表 + 逐行隔离 `@Observable` 选中叶状态 (`TypeclassSidebarSelectionStore`) + 等结构 `Equatable` 列表行** 彻底消除点击时的全列表失效风暴；详情主舞台以 **隔离 `Animatable` 相机 (`TypeclassCameraState` / `TypeclassCanvasViewport`) + 智能侧栏聚焦策略**（节点已清晰落于避让浮卡的安全视口时零跳变、离屏或点击「聚焦」时纯 GPU 120fps 丝滑滑移）驱动 **单一 GPU `Canvas` 引擎 (`TypeclassUnifiedGraphCanvas`)**，将点阵底纹升级为 **2 次 GPU `.tiledImage` 瓷砖绘制 (`TypeclassDraftingTileCache`)**、分离预缓存 **静态世界坐标几何 (`StaticWorldGeometry`) 与逐节点选中边批次 (`SelectionOverlayBatch`)** 并以固定世界字号消除缩放逐帧 `CTFont` 重塑，搭配进程级永久 **`TypeclassLayoutCache`**、`WorkspaceActiveModeGuard` 自动收起弹层与自适应零截断悬浮摘要卡。零 `AnyView` 的 **GeckoGraph (`GeckoTypeNodeView`)** 与 **20 道 Typed Holes 推导台**采用常驻 `ScrollView` 无撕裂 `0.14s` 纯 GPU 交叉淡入 (`TypedHoleSwitchFadeModifier`)、无动画瞬时归顶与持久化候选/已解勾标（零 XP/成就）。 |
| **Hackage 速查 (`Hackage Explorer`)** | 纯哑光雕塑感类型签名主舞台（`StudioCanvasBackdrop`），采用 **`StudioLiquidSegmentedControl`**（`精选` \| `全量` \| `生态包`）+ **`StudioLiquidFilterChipBar`**（含 `bookmark.fill` 图标与实时计数的 `已收藏` 芯片）+ **三作用域 Keep-Alive 侧栏/详情 `ZStack` 纯 GPU 交叉淡入**（索引加载完成即缓存默认 60 行快路径并后台预热精选语法高亮，`<1ms` 切换零空白闪烁）。涵盖 **62 个**精选签名 + 去除冗余字符串副本的纯 UTF-8 字节快路径 **`PreindexedHackageSearch`**（支持箭头/符号空格归一化类型查询，如 `(a->b)->[a]->[b]`、`Monad m=>m a` 与多词组合检索，`<2ms` 检索 **13,336 签名 / 1,500 包**）。支持全端（含 Compact 宽度）跨模块跳链精准选中、`Profunctor` 等零签名命中的生态包自动兜底、搜索结果自动同步详情、**60 项增量「加载更多」分页**、签名/生态包 **`已收藏`** 书签筛选以及 **`延伸精读`** 反向章节/类型类关联。 |
| **实战模式 (`FP Patterns`)** | **18 篇**生产级纯函数式架构模式速查（含 `Tagless Final`、`bracket`/`MonadUnliftIO`、`Data.Vector` 流融合与 `HKD`），配备按标题/标识优先级自动同步详情的防抖搜索、**`StudioLiquidFilterChipBar`** 120fps 液态分类筛选条（O(1) 无防抖切换）与后台预热全部 18 篇双栏语法高亮缓存（`0.0ms` 主线程词法解析 + 常驻滚动容器 `0.15s` 纯 GPU 交叉淡入），配合宽屏（`>= 980pt`）并排 / 竖屏堆叠的 **反模式 vs. 地道写法** 主题无关静谧三色语法对照板。 |
| **Apple Pencil 独立演算板 (`PencilKit`)** | 按章节离主线程单次去重异步持久化的原生 `PKCanvasView` 独立演算板（移除冗余全屏 `.drawingGroup()` 节省 ~22 MB 显存，完善弱引用闭包与 `PKToolPicker` 生命周期），配备纸面底纹切换（`空白 / 点阵 / 方格`）、撤销重做与 PNG 导出。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口、全模块 haskelllearning:// 深度链接路由、scenePhase 落盘与自适应外观容器
│   └── RootShellView.swift           # 唯一根级 NavigationSplitView、120fps 液态弹性 5 模式胶囊、零 Diff 静态归属键、AX 侧栏隔离与单共享 Metal 背景
├── Shaders/
│   └── StudioShaders.metal           # 自定义纯哑光 iOS 17+ [[ stitchable ]] Metal 着色器（纸纹、建筑平直洗染）
├── LottieEngine/
│   ├── LottieModel.swift             # 零第三方依赖轻量 Lottie JSON 模型与异步缓存
│   ├── LottieEvaluator.swift         # 双主题自适应 Canvas 矢量路径求值器
│   └── LottiePlayerView.swift        # 暂停态零 TimelineView、自动离屏暂停的原生 Lottie 视图
├── Theme/
│   ├── EditorialTheme.swift          # 2+1 极简双主题调色板、动态 EditorialAdaptiveColors、全局 studioFontScale 与弹簧动效体系
│   └── EditorialComponents.swift     # 哑光 Metal 表面、120fps 纯 GPU 液态子标签/筛选条原语、动态主题无关语法高亮与 Markdown 缓存、零卡顿打断 60fps 1.0pt 32-Bit 磨砂 4×22 秒像素搜索彩蛋与共享控件
├── Models/
│   ├── CurriculumModels.swift        # 全部 9 份离线 JSON 模型、PrecomputedTypeclassLayout 与 PreparedTypedHole 预渲染模型
│   └── AppStateStore.swift           # @Observable 全局状态（5 模式导航、章节/小节/收获自检/Typed Holes/Hackage 书签/Strudel 草稿持久化、WorkspaceActiveModeGuard 与 flushPendingSaves）
├── Services/
│   └── CurriculumRepository.swift    # 并行双阶段 .mappedIfSafe 后台解码、O(1) 反向跨链索引、定向字号预热与归一化类型签名 UTF-8 检索
├── Features/                         # 各业务模块（统一 Sidebar + Detail 架构：Reader, Reduction, Typeclass, Hackage, Mastery）
├── Resources/
│   ├── Data/                         # 9 份经 GHC 9.10 全量技术审计的离线课程、图谱、模式、闪卡、动效清单与 Hackage 索引 JSON
│   ├── Lottie/                       # 8 份矢量概念交互图解与自定义章节加载动效 Lottie JSON（含 chapter_loading_lambda.json）
│   └── Media/                        # 3 部离线 36 秒慢节奏 1080p 中文三幕高清教学短片 MP4（Fold / Monad / Zipper，含 ①②③ 图内标注）
├── Assets.xcassets/                  # 1024×1024 AppIcon 与 AccentColor
└── Info.plist                        # 多任务 Split View、Stage Manager 多窗口、全方向、指针支持与 haskelllearning:// URL Scheme

HaskellLearningWidget/
├── HaskellLearningWidgetBundle.swift # @main WidgetBundle 入口
├── DailyHaskellCardWidget.swift      # 小 / 中 / 大三尺寸每日概念卡片 Widget（TimelineProvider + 柔白/墨夜/Liquid Glass 适配）
├── DailyCardStore.swift              # 确定性互质步长 64 卡每日不重复轮换引擎（本地午夜刷新 + 深度链接生成）
└── Info.plist                        # com.apple.widgetkit-extension 扩展声明
```

---

## 使用 Xcode 26.6 编译并部署到 iPad（iPadOS 17.0+）

本工程**零外部 Swift Package Manager 依赖**，可直接在离线 macOS 环境下通过 **Xcode 26.6** 快速编译并安装至实体 iPad（支持 iPadOS 17.0 及更高版本，主应用自动构建并内嵌桌面小组件扩展）。

### 1. 打开工程
```bash
open HaskellLearning.xcodeproj
```
> 若新增或移动了 `.swift` 或 `.metal` 文件，可运行 `python3 scripts/generate_xcodeproj.py` 自动重新同步 `HaskellLearning.xcodeproj`（同时维护主应用与 `HaskellLearningWidgetExtension` 目标并保留 `DEVELOPMENT_TEAM`），随后运行 `python3 scripts/verify_swift_project.py` 进行全量静态审计。

### 2. 配置签名（Signing & Capabilities）
1. 在左侧项目导航器中选中根节点 **`HaskellLearning`** → 分别在 Target **`HaskellLearning`** 与 **`HaskellLearningWidgetExtension`** 的 **Signing & Capabilities** 标签页中勾选 **Automatically manage signing**。
2. 在 **Team** 下拉菜单中选择同一 Apple ID / Apple Developer Team。
3. 若提示 Bundle Identifier 冲突，将主应用 `com.michaelshu.haskelllearning.ipad` 与小组件 `com.michaelshu.haskelllearning.ipad.DailyCardWidget` 保持同一反向域名前缀修改即可。

### 3. 开启 iPad 开发者模式并连接真机
1. 连接 iPad 至 Mac，并在 iPad 弹窗中轻点 **「信任此电脑」**。
2. 在 iPad 上打开 **设置 → 隐私与安全性 → 开发者模式** 并重启设备。
3. 在 Xcode 顶部设备选择器中选中 iPad，点击工具栏 **Run** 按钮编译运行；安装后即可在 iPad 桌面长按空白处添加 **「λ 每日概念」**（小 / 中 / 大）小组件。

### 4. 构建配置说明
- **Xcode 版本**: 26.6（`LastUpgradeCheck = 2660`）
- **最低系统版本**: `IPHONEOS_DEPLOYMENT_TARGET = 17.0`
- **设备形态**: `TARGETED_DEVICE_FAMILY = "2"`（原生 iPad 体验）
- **Swift 语言模式**: 主应用 `SWIFT_VERSION = 5.0`，小组件扩展 `SWIFT_VERSION = 6.0`（全面兼容严格并发与 `@Observable`）

---

## iPadOS 触控优先 HIG 适配

- **自适应多任务**：Regular 宽度（全屏、Split View、Stage Manager）采用统一原生 `.listStyle(.sidebar)` `NavigationSplitView` + 悬浮 5 模式胶囊；Compact 宽度（Slide Over & 1/3 Split View）无缝切换为底部 4-Tab `TabView` 与原生目录弹层。
- **纯触控直觉交互**：所有交互按钮遵循 `≥44pt` 触控热区，配备 `StudioHaptics` 细腻触觉反馈与非阻塞底部悬浮 `StudioHudToastView`；支持阅读页微信读书式页面直接涂鸦（Apple Pencil + 手指）、统一「设置」浮层瞬时切换黑白页/字号/专注阅读、底部阅读胶囊弹出式章内跳节与图谱双指锚点缩放拖拽。
- **多窗口与桌面联动**：支持 Stage Manager 自由缩放、独立章节精读窗口并排对照，以及 iPad 桌面小组件轻点一键直达对应精读章节。
- **指针与辅助功能**：全组件支持 `.hoverEffect(.highlight)`、长按 `.contextMenu`、跨应用 `.draggable`、Dynamic Type、VoiceOver、Increase Contrast、Bold Text 与 Reduce Motion（自动关闭弹簧抖动与位移过渡）。

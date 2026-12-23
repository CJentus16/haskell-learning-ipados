# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用（含原生 **WidgetKit 桌面小组件扩展**），全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏 5 模式 120fps 液态切换、并行双阶段冷启动与按需 Keep-Alive 主壳 (`RootShellView`, `HaskellLearningApp`, `AppStateStore`, `CurriculumRepository`)** | 全应用唯一根级 `NavigationSplitView` + 顶部居中 **120fps 液态弹性模式切换胶囊**（`精读 \| 归约 \| 图谱 \| Hackage \| 模式`，零 `matchedGeometryEffect` / `GeometryReader` / `PreferenceKey` 与零 `ViewThatFits`；纯 GPU `Animatable` `LiquidPillThumb` 搭载 `.onGeometryChange` `≥1pt` 防抖测量、点击/1:1 手指搓动液态拉伸 `scaleX` 至 `1.15` / `scaleY` `0.93` 与逐档 `StudioHaptics` 触觉刻度；iPadOS 26 `.glassEffect(.regular.interactive())`，iPadOS 17–18 雕塑感不透明胶囊零实时模糊开销）。采用**并行 `async let` 双阶段 `.mappedIfSafe` 冷启动 + Wave 23 按需首次访问 Keep-Alive 架构**：启动仅挂载当前精读工作区（彻底消除后台抢占挂载卡顿，A10X iPad Pro 10.5" 真机前 4s 主线程耗时下降 **65.7%**，首屏后 99.7% 静默），配合逐槽未订阅外观锁存 (`KeepAliveSlotAppearanceProvider`)、精读专属零 Diff 动态 `EditorialPalette.adaptive`、+210ms 侧栏字号错峰同步、常驻预挂载根级 **`设置` 浮层 (`RootAppearancePopoverOverlay`，真机开合 `4.9–8.3ms` 锁满 120.00Hz)**、静态 O(1) `dismissStudioKeyboard()`、范围隔离 `SidebarTextFieldAccessibilityBridge`、异步防抖落盘 `flushPendingSaves()` 与全路由 `haskelllearning://` 深度链接。 |
| **2+1 极简建筑色彩、120fps 纯 GPU 液态子标签原语与零卡顿冰晶像素彩蛋 (`StudioShaders.metal`, `EditorialTheme`, `EditorialComponents`)** | 严格遵循 Dieter Rams / Linear / Apple Studio **2+1 色彩克制哲学**：92% 纯粹建筑中性色（`柔白` `#FAF9F6` / `#F2F1EC` 与 `墨夜` `#0B0D12` / `#11151E` / `#171C28`）+ 唯一标志性 **Studio Indigo** 主强调色（`#2B4ACB` / `#7C9BFF`）+ 低饱和功能语义色。Wave 23 针对实机 A10X 120Hz 全面升级：`EditorialPalette` 装箱为 8B 单指针 O(1) 判等并新增零重建动态 `UIColor` `adaptive` 调色板；`StudioCanvasBackdrop` 采用静态预烘焙不透明 128×128 纸纹瓷砖 (`StudioPaperGrainTileCache`) 消除全屏逐帧 Metal/透明混合开销（`StudioShaders.metal` 完整保留）；`EditorialFonts` 预计算 O(1) 字号查找表；`StudioWindowTransition` 改用非阻塞 GPU IOSurface 快照（`snapshotView(afterScreenUpdates: false)` + 下一帧纯 GPU 透明度交叉溶解），配合无 `matchedGeometryEffect` 的 `StudioFontScaleSlidingThumb` 与精读滚动自动静默暂停的 60fps 32-Bit 磨砂冰晶像素搜索彩蛋（45s 静置、4×22s 短片、零模糊瞬时打断），以及 `StudioLiquidSegmentedControl` / `StudioLiquidFilterChipBar` 120fps 液态原语。 |
| **20 章 120fps 精读专著、实机 A10X 滚动/切章管线、内容锚定涂鸦与极简双按钮顶栏 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics**、**第 19 章（Free Monad、Tagless Final 与现代效应架构 `effectful`/`Bluefin`）** 与 **第 20 章（GHC 编译管线实战：Core、STG、`foldr`/`build` 列表融合与性能剖析）** 的 **20 章**完整专著（92 节、60 题随堂测验、60 题交互精练习题；全部 9 份离线数据集经 GHC 9.10 与 Swift `JSONDecoder` 全量验证）。**Wave 23 实机 A10X（iPadOS 17.7.8）120fps 精读与侧栏全面重构**：① 原生 `UIScrollView` KVO 桥接 (`ReaderScrollViewBridge`) 零 `@Observable` 逐帧回写 + 纯 UIKit `CALayer` 进度细线 + 常驻 GPU 底部胶囊（全不透明渲染、零离屏透明层与零 `.textSelection` 懒加载卡顿，长短章节滚动 p95 锁满 **8.33ms / 120Hz**）；② 纯 UIKit `CGPath` 缓存涂鸦层 (`ReaderPersistedInkUIView`) 与异步延迟磁盘加载（零主线程 I/O，保留黑/红/取色器/撤销重做与书写/翻页双模式）；③ 侧栏扁平 `ScrollView` + `VStack` + 预计算多字号缓存 + 逐行 `@Observable` 隔离 + 双阶段 0ms 响应点选与纯 UIKit 滚屏对齐；④ 常驻单 `UIScrollView` + 5 块首屏渐进窗口 + 后台全书/三字号静默预热 + GPU 快照微位移淡入切章（跨章/跳节 CA 提交 `10.5–19.4ms`、跳节 `27–34ms`）。**Wave 24 实机 A10X 精读代码块 120Hz 预栅格化管线**：全面引入离主线程预分词/预测量 `PreparedCodeSurface`、串行后台 `@2x` 不透明光栅缓存 `ReaderCodeRasterCache`（活跃章强保留防 `NSCache` 滚动驱逐、仅真主题切换同步重绘）与 16 视图复用池 `MonographCodeSurfacePool`（仅像素真溢出时按需挂载原生 `UIScrollView`，零嵌套 SwiftUI `ScrollView(.horizontal)` 与零主线程 CoreText 排版），并配合离主线程泛型元数据预热 `ReaderTypeMetadataPrewarmer` 与扁平化轻叶组件（移除滚动行内 `EditorialWrapLayout` / 重型自定义 `ButtonStyle` / 指针交互），第 14 章 `Zippers` 长代码精读实机滑动实现 **0 代码块卡顿**、**p95 锁满 8.33ms / 120Hz**。**Wave 25 精读侧栏与正文下滑 120fps 全面零卡顿**：侧栏将 `ChapterSidebarHeaderPanel`（进度与筛选条）固定于垂直滚动容器之上、设置 `UIScrollView.isOpaque = true` + 预混合全不透明选中底色 `SidebarOpaqueColors` 与零多遍测量的轻量平铺行；精读正文全面上线离主线程预分词/预测量 `PreparedProseSurface`、串行后台 `@2x` 不透明光栅缓存 `ReaderProseRasterCache` 与 32 视图 UIKit 复用池 `MonographProseSurfacePool`（单层 `CALayer.contents` O(1) `sizeThatFits`、iOS 17 `registerForTraitChanges` 瞬时黑白页适配与零 `import CoreText`），根治下滑期间主线程 CoreText 排版与字形栅格化卡顿。顶栏右上角保持双纯图标按钮（`涂鸦` + `设置`），底部进度胶囊内嵌 `目录 \| 书摘与笔记`，精选内置第 06/11/14/15/16/17/18/19/20 章 **9 部** 36 秒 1080p 中文三幕概念精讲短片。 |
| **每日概念桌面小组件 — 小 / 中 / 大三尺寸 (`HaskellLearningWidgetExtension`)** | 概念闪卡功能专属升格为原生 **iPadOS WidgetKit 桌面小组件扩展**（`com.michaelshu.haskelllearning.ipad.DailyCardWidget`），直接打包全部 **64 张**核心概念卡片（`flashcards.json`）。内置确定性互质步长轮换引擎 **`DailyCardStore`**（`stride = 23`, `gcd(23, 64) == 1`，以本地时区 `startOfDay` 计算日序），数学保证任意相邻两天卡片严格不同且不重复章节、任意连续 64 天完整遍历全部 64 个概念零重复，配合本地午夜 `TimelineProvider` 自动刷新（`.after(tomorrowMidnight)`）。完整适配 **小（`.systemSmall`）+ 中（`.systemMedium`）+ 大（`.systemLarge`）** 三种版式与 `柔白`/`墨夜` 及 Liquid Glass 渲染模式，轻点卡片通过 `haskelllearning://chapter/<id>` 直达主应用对应章节精读。 |
| **归约步进、零阻塞 CoreAudio DSP 与 4 座 120fps 纯函数交互工坊 (`Reduction Studio` & `InteractivePlaygroundsView`)** | 侧栏与主舞台全面升级 **120fps 纯 GPU 液态子标签与 Keep-Alive 跨子页交叉淡入**（零 `matchedGeometryEffect`）：顶部固定 `StudioSidebarSearchField` + **`StudioLiquidSegmentedControl`** 搓动/点击切换 **`等式归约` \| `交互工坊`**、**`StudioLiquidFilterChipBar`** 5 分类 O(1) 筛选，双侧栏与双详情窗常驻 Keep-Alive `ZStack`（450ms 静默预热工坊、0.15s/0.16s 纯 GPU 透明度+微缩放交叉切换且切离即刻暂停视频/音频/自动步进）。**等式归约模式**内置 **21 套** Call-by-Need / 融合 / 效应 / Transformers / STM / Optics / CPS 归约场景（42 变体、234 步），配内联 **Variant 下拉菜单**、**Wave 24 实机 P0 崩溃与卡死彻底修复**——新增非递归类型擦除边界 `ReductVisualChildSlot`（`Body == AnyView`, `maxDepth = 16`）根治 `图形块`/`混合` 视图递归元数据导致的 iPadOS 17.7.8 栈溢出闪退（`EXC_BAD_ACCESS`，全 18 场景 198 步零崩溃），并以解耦 `LazyVStack` + 确定性尺寸 `ReductionConceptMediaDrawer` + AST `.fixedSize()` 彻底消除 `原理动态演示` 展开/收起时的 1.7s 布局递归卡死（实机 0 Hang、峰值帧耗时下降 **10.7×**）——**Wave 25 新增 `观察推演`「轻点规约」三拍触控编排与流畅 120fps 左侧栏动效**（按压回弹 + 轻触反馈、自定义单次矢量 Lottie `redex_tap_spark.json` 与纯 GPU 表达式形态蜕变，归约侧栏采用逐行状态隔离、左侧强调轨展开与单次 `sidebar_select_pulse.json` 脉冲，静止后 0.0% 闲置 CPU）——以及 **`StudioLiquidSegmentedControl`** 驱动的 `Reduct` 渐隐切换（`图形块` ⇄ `混合` ⇄ `纯代码`）及 `观察推演` \| `预测挑战`、自适应不裁切的双栏/单栏工作台（修复专注阅读切换后宽屏溢出，展开 `原理动态演示` 抽屉仍保持 **0.0pt 零拉伸**）。**交互工坊模式**集成 **4 座** 120fps 纯函数仪器：① **`Cube Composer`**（5 关高阶函数流水线）；② **`Enso Dataflow`**（精密推子、单 `Canvas` 彗星流光，严格遵循 Haskell 负数括号语法 `Just (-6)` / `Right (-6)` 与向下取整 `div` 语义）；③ **`Strudel Rhythm`**（16 步径向罗盘节拍环）；④ **`Strudel Studio`**（5 乐器 4 小节实时复音纯函数编曲台，支持 400ms 防抖本地草稿持久化与默认示范曲一键还原）。实时音频引擎全面采用 **非阻塞 `withLockIfAvailable` + 预分配事件缓冲 + 预计算乘法衰减包络 + 离主线程串行 `AVAudioEngine` 启动**，零主线程卡顿与零 CoreAudio 优先级反转。 |
| **单画布 120fps 类型类图谱、GeckoGraph 与持久化 Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG，全面采用 **`StudioLiquidSegmentedControl`**（`代数图谱` \| `Typed Holes`）+ **`StudioLiquidFilterChipBar`**（O(1) 簇筛选与延迟相机适配）+ **侧栏与详情双 Keep-Alive `ZStack` 纯 GPU 交叉淡入**（进入 450ms 后离主线程静默预热全部 20 题 `PreparedTypedHole`、全 24 节点边路径批次与专著语法高亮，零闪白、零重建卡顿、跨模块跳链前自动收起键盘零 SwiftUI 警告）。**Wave 22 零卡顿 120fps 左侧边栏点选与相机架构**：侧栏以 **预计算 O(1) 邻接表 + 逐行隔离 `@Observable` 选中叶状态 (`TypeclassSidebarSelectionStore`) + 等结构 `Equatable` 列表行** 彻底消除点击时的全列表失效风暴；详情主舞台以 **隔离 `Animatable` 相机 (`TypeclassCameraState` / `TypeclassCanvasViewport`) + 智能侧栏聚焦策略**（节点已清晰落于避让浮卡的安全视口时零跳变、离屏或点击「聚焦」时纯 GPU 120fps 丝滑滑移）驱动 **单一 GPU `Canvas` 引擎 (`TypeclassUnifiedGraphCanvas`)**，将点阵底纹升级为 **2 次 GPU `.tiledImage` 瓷砖绘制 (`TypeclassDraftingTileCache`)**、分离预缓存 **静态世界坐标几何 (`StaticWorldGeometry`) 与逐节点选中边批次 (`SelectionOverlayBatch`)** 并以固定世界字号消除缩放逐帧 `CTFont` 重塑，搭配进程级永久 **`TypeclassLayoutCache`**、`WorkspaceActiveModeGuard` 自动收起弹层与自适应零截断悬浮摘要卡。**Wave 24 实机 A10X 三层 GPU 图谱合成与 Typed Holes 自动下移推导**：图谱主画布升级为原生 `UIScrollView` 驱动的 **3 层 GPU `CALayer` 合成引擎 (`TypeclassGPUGraphViewportView` / `TypeclassGPUGraphHostView`)**——`CAReplicatorLayer` 点阵底纹 + 后台离主线程预烘焙静态世界图层 + 局部选中高亮叠加层（缩放静止后再异步升级高清采样、移除缩放百分比工具栏动态重排），实机平移缩放达成 **259/259 帧锁死 120.00Hz（mean/p95/p99/max = 8.33ms，0 卡顿）**；**Typed Holes 类型统一推导台**全面升级渐进时间轴与自动下移跟随滚动（推进每步推导自动平滑滚动定位至最新步进卡与操作区，实机自动下移 **`+1008.5pt`**，无需手动下滑），仍保持常驻 `ScrollView` 无撕裂 `0.14s` 纯 GPU 交叉淡入 (`TypedHoleSwitchFadeModifier`)、无动画瞬时归顶与持久化候选/已解勾标（零 XP/成就）。**Wave 25 左侧栏交互全面升级**：在严格逐行 `@Observable` 隔离下新增触控按压回弹、左侧强调轨弹性生长、单次 `sidebar_select_pulse.json` 节点脉冲、谱系徽章微移与子页/簇筛选纯 GPU 过渡。 |
| **Hackage 速查 (`Hackage Explorer`)** | 纯哑光雕塑感类型签名主舞台（`StudioCanvasBackdrop`），采用 **`StudioLiquidSegmentedControl`**（`精选` \| `全量` \| `生态包`）+ **`StudioLiquidFilterChipBar`**（含 `bookmark.fill` 图标与实时计数的 `已收藏` 芯片）+ **三作用域 Keep-Alive 侧栏/详情 `ZStack` 纯 GPU 交叉淡入**（索引加载完成即缓存默认 60 行快路径并后台预热精选语法高亮，`<1ms` 切换零空白闪烁）。涵盖 **62 个**精选签名 + 去除冗余字符串副本的纯 UTF-8 字节快路径 **`PreindexedHackageSearch`**（支持箭头/符号空格归一化类型查询，如 `(a->b)->[a]->[b]`、`Monad m=>m a` 与多词组合检索，`<2ms` 检索 **13,336 签名 / 1,500 包**）。支持全端（含 Compact 宽度）跨模块跳链精准选中、`Profunctor` 等零签名命中的生态包自动兜底、搜索结果自动同步详情、**60 项增量「加载更多」分页**、签名/生态包 **`已收藏`** 书签筛选以及 **`延伸精读`** 反向章节/类型类关联。**Wave 25 左侧栏动效升级**：引入逐行 `@Observable` 选中与书签隔离 (`HackageSidebarSelectionStore`)、触控按压回弹、左侧强调轨与微脉冲环、书签微弹动效以及作用域/筛选/`+60` 分页纯 GPU 流畅落位。 |
| **实战模式 (`FP Patterns`)** | **18 篇**生产级纯函数式架构模式速查（含 `Tagless Final`、`bracket`/`MonadUnliftIO`、`Data.Vector` 流融合与 `HKD`），配备按标题/标识优先级自动同步详情的防抖搜索、**`StudioLiquidFilterChipBar`** 120fps 液态分类筛选条（O(1) 无防抖切换）与后台预热全部 18 篇双栏语法高亮缓存（`0.0ms` 主线程词法解析 + 常驻滚动容器 `0.15s` 纯 GPU 交叉淡入），配合宽屏（`>= 980pt`）并排 / 竖屏堆叠的 **反模式 vs. 地道写法** 主题无关静谧三色语法对照板。 |
| **Apple Pencil 独立演算板 (`PencilKit`)** | 按章节离主线程单次去重异步持久化的原生 `PKCanvasView` 独立演算板（移除冗余全屏 `.drawingGroup()` 节省 ~22 MB 显存，完善弱引用闭包与 `PKToolPicker` 生命周期），配备纸面底纹切换（`空白 / 点阵 / 方格`）、撤销重做与 PNG 导出。 |
| **Wave 26 全应用视觉克制与「布局自明」精简** | 贯穿精读专著、设置浮层、归约步进与交互工坊、类型类图谱与 Typed Holes、Hackage 速查、实战模式及 WidgetKit 小组件的 Dieter Rams 级减法审视：移除冗余副标题、重复分区标题与计数条、代码板重复 `Haskell` 角标及说明性提示文案，完整保留全部 Haskell 教学内容与 VoiceOver 语义标注；同时在 `EditorialComponents` 中将最后 2 处 `.matchedGeometryEffect(` 替换为纯 GPU `Animatable` 滑动与透明度过渡，实现全仓库 **0 `matchedGeometryEffect`**。 |
| **Wave 27 深度教学交互、真 Hoogle α-等价检索、第 5 座工坊与可交互桌面/锁屏小组件** | ① **真 Hoogle α-等价与参数重排多态类型检索 (`HoogleTypeCanonicalizer`)**：纯 Swift 零依赖离主线程预索引全部 62 精选 + **13,336 全量签名**（解码 + 预索引合计 ~86ms，单次检索 ~1ms），剥离 `name ::` / `forall` / `Constraint =>` 后生成确定性左至右 α-骨架与参数顺序无关指纹（`(x -> y) -> [x] -> [y]` 与 `[a] -> (a -> b) -> [b]` 精准命中 `map`，`(x -> y) -> m x -> m y` 精准命中 `fmap`），并在命中侧栏行以克制微标签展示 `α-等价` / `参数重排`；② **精读代码点按速查、58 题交互练习、双窗口与无障碍**：在 `MonographCodeSurfaceUIView` 零嵌套滚动视图下支持轻点 Haskell 符号瞬时弹出 `ReaderSymbolInspectorCard` 签名/直觉/跳转浮卡，为全部 **58 道习题**新增折叠式「交互填空验证」并持久化完成勾标，底部胶囊新增 iPadOS **`分屏独立窗口阅读`**，同时补齐逐句/逐行 VoiceOver `UIAccessibilityElement` 与限幅系统 **Dynamic Type**；③ **第 5 座交互工坊 `Optics / Lens 焦点镜`、工坊升级与 3 部新 1080p 短片**：新增不可变嵌套记录焦点镜工坊（`Lens` / `Prism` / `Traversal` 与结构共享脊柱高亮）、`Cube Composer` 新增「自由沙盒」、`Strudel Studio` 新增 4 套编曲模板 + 3 槽位本地持久化与纯 Swift 离主线程 **44.1kHz 16-bit 立体声 `.wav` 渲染导出**，并补齐第 15/16/17 章 3 部 36 秒 1080p 中文三幕高清短片（`monad_transformer_stack.mp4`、`thunk_space_leak.mp4`、`stm_transaction_retry.mp4`，全 6 部短片与全部 20 章 `relatedLab` / `animations_manifest.json` 映射由 JSON 驱动）；④ **28 节点类型类图谱、容器实例矩阵、静默离峰预热与 20 篇去重实战模式**：新增 `MonadFix`、`Bifoldable`、`Bitraversable`、`Comonad` 四大代数节点（0 重叠 DAG）与全节点「常见容器实例」矩阵、`TypeclassGPUGraphPrewarmer`（精读静置 ≥2.8s 微切片预热三层 GPU 位图与泛型元数据），去重 `Tagless Final` 并扩充 `Streaming / Conduit`、`QuickCheck`、`Type Families` 至 **20 篇**无重复实战模式；⑤ **iPadOS 17 `AppIntents` 可交互翻转/切换小组件与 `.accessoryRectangular` 锁屏小组件**：主屏小/中/大组件支持 `FlipDailyCardIntent` 直接正反面翻转与 `CycleDailyCardIntent` 每日换卡，新增锁屏/待机 `.accessoryRectangular` 版式；⑥ **离线数据契约守护 (`scripts/verify_curriculum_contracts.py`)**：一键审计全部 9 份 JSON、无重 ID/标题、28 节点无环 DAG、全 20 章工坊映射与 6 部 MP4 / 10 份 Lottie 磁盘完整性。 |
| **Wave 28 全应用设计系统收敛、主色克制层级与 5 项空间工艺精修** | ① **单源设计系统收敛 (`EditorialTheme`, `EditorialComponents`, `RootShellView`)**：统一 5 档同心圆角 **`StudioRadius`**（`xs=6 / sm=10 / md=14 / lg=18 / pill=999`）、导出单源 UIKit 光栅调色板 **`EditorialRasterColors`**（全面清除 `ChapterReaderView` 78 处与 `Reduction` 硬编码十六进制色值）、将 5 个工作区侧栏按压反馈收敛至零 `@Environment` 的 **`StudioSidebarRowButtonStyle`** 并把 `StudioSlidingSegmentedControl` 全面收敛至 **`StudioLiquidSegmentedControl`**；② **主色克制层级与墨夜层级抬升**：新增 **`tintedSelectionFill/Border/Ink`** 轻靛蓝选中语义，使 `Optics / Lens` 与 `Strudel Studio` 每屏严格仅保留单一实心 `#2B4ACB` 主行动按钮（`提交新版本` / `试听整曲`）并为 Strudel 5 声部配备独立和谐乐器色板；抬升墨夜四阶明度阶梯（`#0B0D12` 画布 → `#11151E` 代码井 → `#171C28` 卡片 → `#1D2332` 悬停层）并施加 `0.5pt` 顶部内边缘高光 **`cardTopHighlight`** / `.studioTopHighlight(...)`；③ **5 项高密度空间工艺修复**：精读顶部新增不透明遮帘 + `14pt` 渐隐与 `2pt` 进度细线（杜绝正文穿透蓝线）、阅读胶囊停靠右下角释放居中正文视域、代码点按速查升级为代码行锚定带尖角浮卡（被点符号 100% 保持可见）；28 节点类型类图谱上线走廊避让概念边路由与簇标题不透明光环遮罩（`Monad → Comonad` 零穿标题 + 全景 `62%` 清晰可读）；Hackage 侧栏左强调轨拉出 `12pt` 呼吸间距，实战模式侧栏补齐逐行隔离流式轨脉动与 `sidebar_select_pulse`。 |
| **Wave 29 全系统控件/动效统一、代码点按直跳 Hackage 根治与全量控件盘点** | ① **跨 5 模块同名同功能控件与动效完全统一 (`EditorialComponents`, `EditorialTheme`)**：完成全应用 5 工作区及 WidgetKit 全部交互控件与动效盘点，并将重复/分叉控件全面收敛至共享原语——**`StudioBookmarkButton` / `StudioBookmarkGlyph` / `StudioBookmarkMotion` / `StudioBookmarkFeedback`** 统一 `精读` 与 `Hackage` 朱砂红（`palette.vermilion`）书签视觉、4 关键帧纯 GPU 弹跳倾角动效、`StudioHaptics.tap()` 及 `bookmark.fill`/`bookmark.slash` HUD；**`StudioDisclosureChip`** 与内置触觉/可选 `instantBodySwap` 的 `EditorialFluidDisclosure` 统一全部展开收起交互；**`StudioResetButton`** 统一 5 工作区全部重置按钮（`arrow.counterclockwise` 弹跳 + `0.42` 禁用态 + 触觉）；**`StudioSidebarSelectionRail` / `StudioSidebarSelectPulse` / `StudioSidebarFilterSettleModifier`** 统一全 5 侧栏纯 GPU 选中轨、双环微脉冲、筛选落位与 `StudioHaptics.selection()`；**`StudioCrossLinkPill`** 统一全应用跨模块跳链（前导目标图标 + 尾随 `arrow.up.right` + `≥44pt` 热区）；零 `@Environment` **`StudioLiteTactileButtonStyle`** 彻底清除精读区全部 36 处 `.buttonStyle(.plain)` 恢复 120fps 触控回弹；`Strudel Studio` `整曲循环 \| 单节精修` 迁移至 **`StudioLiquidSegmentedControl`** 并为 `清空整曲` / `清空槽位` 补齐 `.confirmationDialog`；合并重复分享页、空态与草稿纸提示至 **`StudioActivityShareSheet`**、字号自适应 **`StudioSidebarEmptyState`** 与全局 `StudioHudToastView`；② **精读代码点按速查 → Hackage 直跳全链路根治 (`CurriculumModels`, `AppStateStore`, `CurriculumRepository`, `HackageExplorerView`, `ChapterReaderView`)**：`ReaderSymbolInspectionResult` 携带精确 `HackageIndexSignature` 并经 `AppStateStore.jumpToHackageIndexSignature(_:)` 直达 Hackage `全量` 且置顶/滚动高亮对应条目（彻底根治 `take` 等符号被精选子串劫持至 `System.FilePath & System.Directory` 的缺陷）；`lookupSymbolForTap` 新增模块限定前缀消歧（`M`/`Map`/`S`/`T`/`TIO`/`BS`/`V`/`Gen`/`Range`）、同大小写类别约束（消除 `bs`/`rs`/`d1`/`num` 误匹配）与 `0.9s` 预热/点按即加载；`PreindexedHackageSearch` 升级 4 档符号名排序（`Prelude` 优先，`take`/`drop`/`head`/`elem`/`Show` 等均排 #1）并修复 `hackage_index.json` `"class"` 类型类筛选（162 项）；精读 `ReaderSymbolInspectorCard` 对 `Show`/`Eq`/`Ord`/`==`/`show` 等同时展示 `在 Hackage 查看` 与 `在图谱中定位`，并补齐切页、离屏、起滚、改宽与改字号自动收起及 `56pt` 顶栏安全边距。 |
| **Wave 31 全代码库 BAMA 模块化拆分、长函数拆解、47 项原生单元测试护城河与 `ARCHITECTURE.md`** | 遵循 BAMA 单向依赖与深度模块方法论完成零行为变更全量重构：① **22 → 79 份高内聚 Swift 文件**（主应用 `75` 份 + 小组件顶层 `4` 份，全局文件名无碰撞），彻底拆解 `ChapterReaderView`、`EditorialComponents`、`TypeclassGraphView`、`InteractivePlaygroundsView`、`ReductionStepperView`、`CurriculumRepository`、`HackageExplorerView` 等全部巨型文件与 70+ 处长函数/SwiftUI `body`；② **原生托管单元测试护城河 (`HaskellLearningTests`)**：新增无 `.entitlements`、零真机签名影响的 `XCTest` 目标（直接编译 `DailyCardStore.swift` + `@testable import HaskellLearning`），**7 个测试套件共 47 项确定性表驱动单元测试全部通过（1.92s）**，覆盖 `HoogleTypeCanonicalizer`、`PreindexedHackageSearch`、`lookupSymbolForTap`、`DailyCardStore` 十年 3,650 天互质双射、`LottieEvaluator`/`LottieThemeAdapter`、28 节点图谱无环布局、`EditorialInlineMarkdown`、`HaskellSyntaxHighlighter`、`ExercisePracticeExtractor`、`GeckoTypeSignatureParser`、`ReductExpressionParser` 与 `StudioPureEvaluator`；③ **双构建零告警与架构文档**：Debug Simulator 测试与 ARM64 Release 真机构建均达 **0 警告 / 0 错误**，并落地根级 **`ARCHITECTURE.md`** 记录单向依赖分层、79 文件映射与全部硬性性能不变量。 |
| **Wave 32 全课程内容闭环：21 归约场景、60+60 测验习题满编与 9 部 1080p 概念短片** | 完成最后三块高阶教学内容闭环并全面接入归约分类器、媒体抽屉与单元测试护城河：① **新增 3 套高阶等式归约场景（`18 → 21` 场景 / `42` 变体 / `234` 步）**：补齐 `#19 monad-transformer-lift`（Ch.15 `ReaderT`/`ExceptT` 堆叠与 `lift` 穿透）、`#20 stm-retry-orelse`（Ch.17 STM `TLog` 乐观回滚、`retry` 挂起与 `orElse` 原子切换）与 `#21 optics-lens-van-laarhoven`（Ch.18 `Const` 读取与 `Identity` 结构共享更新），同步接入 `ReductionScenarioClassifier` 分类/副标题/推荐类型类与 `ReductionConceptMediaDrawer` 视频直连；② **全 20 章严格 3 测验 + 3 交互习题满编（`60` 测验 + `60` 交互习题）**：补齐 Ch.09 `countNonEmptyLines`（`withFile` + 严格 `hGetContents'`）与 Ch.10 `evalRPN`（`foldM` + `Either`），全部 60 题均通过 `ExercisePracticeExtractor` 紧凑模板与干扰项校验；③ **新增 3 部 36 秒 1080p 中文三幕高清短片（`6 → 9` 部 MP4、`16` 项动效清单）**：补齐 Ch.18 `gadts_optics_focus.mp4`、Ch.19 `tagless_final_effects.mp4` 与 Ch.20 `ghc_core_list_fusion.mp4`（覆盖 Ch.06/11/14/15/16/17/18/19/20），零缺字并同步更新 `HaskellLearningTests` 严格契约断言。 |
| **Wave 33 实机 A10X（iPadOS 17.7.8）9 项全链路性能优化、P0 叠加修复与零爆音 CoreAudio DSP** | 针对实体 iPad Pro 10.5"（A10X / iPadOS 17.7.8）完成全部 9 项实机性能、交互与音频根治并通过 Release 真机实测：① **分阶段静默启动预热管线 (`StudioStagedStartupPrewarmObserver`)**：首屏 0ms 零回归，Stage 1（`+350ms` `.utility` 遇滚/设置让路）预热次级数据、Hackage 全量索引、Patterns/Hackage/Reduction 缓存、双主题图谱位图及离主线程泛型元数据并将冷切换延迟降至 `16ms`；Stage 2（`+1.8s` 闲置每 `350ms` 节拍、低电量/内存警告自动让停）后台错峰预挂载 `.patterns → .hackage → .reduction → .typeclass` 并以 O(5) `StudioSidebarSearchFieldRegistry` 替代全侧栏子树遍历；② **P0 Hackage 叠绘精读根治与 `专注阅读` 精简**：`KeepAliveVisibilityModifier` 升级硬隔离 UIKit `isHidden` + `CATransaction.setDisableActions(true)` 与每槽不透明画布底色，`AppStateStore.jumpTo*` 原子无动画提交，Hackage 侧栏/详情重构为原子单活动槽杜绝作用域重影，移除冗余 `专注阅读` 开关（保留原生 `NavigationSplitView` 侧栏折叠）；③ **120Hz 精读滚动/侧栏恢复与全 4 侧栏 0 延迟点选**：精读侧栏切换 `LazyVStack` 并按需挂载 `StudioSidebarSelectPulse` 消除 40 个常驻 `KeyframeAnimator`，精读正文移除滚动行 `.studioTopHighlight`/`.hoverEffect` 并升级 4pt 宽度分桶防 CoreText 缓存穿透 + `EditorialFlowLayout.Cache` 缓存测量；全 4 侧栏统一 `delaysContentTouches = false`、`Transaction(disablesAnimations: true)` 原地详情更新与 128 项 `HackageDeclarationHighlightCache` LRU 缓存；④ **归约交互工坊丝滑切换与 Strudel Studio 真机 CoreAudio 零爆音**：`ReductionResetToolbarContent` 零导航栏重建且无 iPadOS 17 灰显残留、预注入视口宽度消除首帧双倍重排、`1.2s` 工坊静默预热与逐工坊 Keep-Alive；`StudioSongDSPState` 重构为声部外层/帧内层 + 2048 点 `Float` 正弦查找表 + 无锁 SPSC 环形队列（实机 A10X Release 512 帧仅 **`0.179ms`**，占 RT 预算 **1.68%**），共享音频队列 + `.playback` 512 帧缓冲与全生命周期中断/路由/配置变更自动恢复；⑤ **类型类图谱 1 帧双主题瞬切与 51 项测试护城河**：图谱常驻 Keep-Alive 零视口销毁、`64MB` 双主题位图预烘焙 + 反向主题后台补烘并接入 `StudioWindowTransition` `160ms` 就绪屏障实现 `柔白 ↔ 墨夜` 单帧统一过渡，新增 `StrudelSongDSPTests`（全工程 **8 套件 / 51 测试** 0 警告全通过）。 |

---

## 目录结构 / Project Layout

完整 79 份生产 Swift 文件与单向依赖分层详见 [ARCHITECTURE.md](ARCHITECTURE.md)。

```text
HaskellLearning/                      # 主应用目标（75 份 Swift 源码 + 1 份 Metal 着色器）
├── App/                              # 5 份：@main 多窗口入口、根级 Keep-Alive 主壳、120fps 液态 5 模式胶囊与调试基准
├── Shaders/
│   └── StudioShaders.metal           # 自定义纯哑光 iOS 17+ [[ stitchable ]] Metal 着色器（纸纹、建筑平直洗染）
├── LottieEngine/
│   ├── LottieModel.swift             # 零第三方依赖轻量 Lottie JSON 模型与预索引图层表
│   ├── LottieEvaluator.swift         # 双主题自适应 Canvas 矢量路径求值器与 LottieThemeAdapter
│   └── LottiePlayerView.swift        # 暂停态零 TimelineView、自动离屏暂停的原生 Lottie 视图
├── Theme/                            # 13 份：2+1 调色板、字体/动效、内联 Markdown、Haskell 语法高亮、液态控件、冰晶像素彩蛋与共享原语
├── Models/                           # 3 份：9 份离线 JSON 模型（Foundation-only）、Sugiyama DAG 布局引擎与 @Observable 全局状态
├── Services/                         # 3 份：并行双阶段 CurriculumRepository、HoogleTypeCanonicalizer 与 PreindexedHackageSearch
├── Features/                         # 48 份：Reader(17)、Reduction(16)、Typeclass(9)、Hackage(4)、Mastery(2)
├── Resources/
│   ├── Data/                         # 9 份经 GHC 9.10 全量技术审计的离线课程、图谱、模式、闪卡、动效清单与 Hackage 索引 JSON
│   ├── Lottie/                       # 9 份矢量概念图解、章节加载动效与触控微动效 Lottie JSON（含 chapter_loading_lambda.json, redex_tap_spark.json）
│   ├── Media/                        # 9 部离线 36 秒慢节奏 1080p 中文三幕高清教学短片 MP4（Fold / Monad / Zipper / Monad Transformer / Thunk 空间泄漏 / STM 事务重试 / GADTs & Optics / Tagless Final / GHC Core 融合）
├── Assets.xcassets/                  # 1024×1024 AppIcon 与 AccentColor
└── Info.plist                        # 多任务 Split View、Stage Manager 多窗口、全方向、指针支持与 haskelllearning:// URL Scheme

HaskellLearningWidget/                # WidgetKit 小组件扩展（Swift 6.0，4 份顶层 Swift 文件）
├── HaskellLearningWidgetBundle.swift # @main WidgetBundle 入口
├── DailyHaskellCardWidget.swift      # AppIntents 可交互翻转/换卡与时间线 Provider
├── DailyCardWidgetLayouts.swift      # 小 / 中 / 大主屏版式 + 锁屏 .accessoryRectangular 版式
├── DailyCardStore.swift              # Foundation-only 互质步长 64 卡每日不重复轮换引擎（同时直编入单元测试）
└── Info.plist                        # com.apple.widgetkit-extension 扩展声明

HaskellLearningTests/                 # 托管模拟器 XCTest 单元测试护城河（8 个测试套件，51 项确定性单元测试）
├── HoogleTypeCanonicalizerTests.swift
├── PreindexedHackageSearchTests.swift
├── SymbolTapLookupTests.swift
├── DailyCardStoreTests.swift
├── LottieEngineTests.swift
├── CurriculumAndParsersTests.swift
├── PureEnginesExpansionTests.swift
└── StrudelSongDSPTests.swift

ARCHITECTURE.md                       # 单向依赖分层、79 份生产 Swift 文件映射与硬性架构/性能不变量文档

scripts/
├── generate_xcodeproj.py             # 同步主应用、WidgetKit 扩展与 HaskellLearningTests Xcode 工程
├── verify_swift_project.py           # Swift 语法、import 白名单、iPadOS 17 API、3 目标配置与资源静态审计
└── verify_curriculum_contracts.py    # 9 份离线 JSON 契约、去重、28 节点无环 DAG 与音视频/Lottie 资产完整性校验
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
- **纯触控直觉交互**：所有交互按钮遵循 `≥44pt` 触控热区，配备 `StudioHaptics` 细腻触觉反馈与非阻塞底部悬浮 `StudioHudToastView`；支持阅读页微信读书式页面直接涂鸦（Apple Pencil + 手指）、统一「设置」浮层瞬时切换黑白页与字号、底部阅读胶囊弹出式章内跳节与图谱双指锚点缩放拖拽。
- **多窗口与桌面联动**：支持 Stage Manager 自由缩放、独立章节精读窗口并排对照，以及 iPad 桌面小组件轻点一键直达对应精读章节。
- **指针与辅助功能**：全组件支持 `.hoverEffect(.highlight)`、长按 `.contextMenu`、跨应用 `.draggable`、Dynamic Type、VoiceOver、Increase Contrast、Bold Text 与 Reduce Motion（自动关闭弹簧抖动与位移过渡）。

---

## 动效与 Lottie 极简原则

- **原生 GPU 优先**：交互反馈与状态过渡优先采用原生 SwiftUI GPU 动效（`keyframeAnimator`、`Canvas`、SF `.symbolEffect`、`EditorialMotion` 弹簧）与 1080p Manim `.mp4`，不主动将普通控件改写为 Lottie。
- **既有 Lottie 冻结**：保留现有加载器（`chapter_loading_lambda`）、红子轻点微火花（`redex_tap_spark`）及 5 份规约矢量图板，不做无意义重设计。
- **极简约束（仅在确需新增 Lottie 时遵守）**：仅使用纯 Swift `LottieEngine` 支持的 `ty:4` Shape Layer（`gr/rc/el/sh/fl/st/tm/tr`，禁用渐变/遮罩/文本/表达式），圆头圆角描边（`lc=2/lj=2`），严格取色自 `EditorialPalette` 2+1 色板并在 `LottieThemeAdapter` 登记浅/深映射；非加载器一律 `playOnce` 播完卸载（闲置 CPU `0.0%`），并登记 `representativeStaticProgress` 保障 `Reduce Motion` 非空静帧。

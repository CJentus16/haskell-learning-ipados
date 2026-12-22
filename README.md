# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用（含原生 **WidgetKit 桌面小组件扩展**），全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏 5 模式 120fps 液态切换与零冷启卡顿 Keep-Alive 主壳 (`RootShellView`, `CurriculumRepository`)** | 全应用唯一根级 `NavigationSplitView` + 顶部居中 **120fps 液态弹性模式切换胶囊**（`精读 \| 归约 \| 图谱 \| Hackage \| 模式`，零 `matchedGeometryEffect` / `GeometryReader` / `PreferenceKey` 与零 `ViewThatFits`；纯 GPU `Animatable` `LiquidPillThumb` 搭载 `.onGeometryChange` `≥1pt` 防抖测量、点击/1:1 手指搓动液态拉伸 `scaleX` 至 `1.15` / `scaleY` `0.93` 与逐档 `StudioHaptics` 触觉刻度；iPadOS 26 `.glassEffect(.regular.interactive())`，iPadOS 17–18 `.regularMaterial` 降级）。采用**零冷启卡顿交错预挂载 + 零 Diff Keep-Alive 单着色器架构**：启动 0ms 负担直达精读，随后以 `.utility` 低优先级交错分帧后台预挂载全部 5 个标签（侧栏 Frame N / 详情 Frame N+1 + 零干扰触控守卫），同步离主线程后台预热 `hackage_index.json`（13,336 签名 / 1,500 包 `PreindexedHackageSearch`）与全量缓存，并彻底消除各工作区首帧重复重建与滚动离屏阴影（`<4ms` 挂载、首次切页 `<1ms` 纯 GPU 透明度翻转、锁定 120fps 滚动）；8 份 Metal 背景合并为唯一共享 `StudioCanvasBackdrop()`，`StudioAppearanceButton()` 全 5 模式常驻免导航栏重建。支持 `haskelllearning://chapter/<id>` 深度链接与轻量 **`StudioHudToastView`**。 |
| **2+1 极简建筑色彩、半透明磨砂冰晶 4 幕 22 秒像素剧情彩蛋与 120fps 共享侧栏原语 (`StudioShaders.metal`, `EditorialTheme`, `EditorialComponents`)** | 严格遵循 Dieter Rams / Linear / Apple Studio **2+1 色彩克制哲学**：92% 纯粹建筑中性色（`柔白` `#FAF9F6` / `#F2F1EC` 与 `墨夜` `#0B0D11` / `#0E1117`）+ 唯一标志性 **Studio Indigo** 主强调色（`#2B4ACB` / `#7C9BFF`）+ 低饱和功能语义色，配合零反光纯哑光 `[[ stitchable ]]` Metal 着色器（`studioPaperGrain` / `architecturalField`）。**动态主题无关 `AttributedString` 引擎**叠加原生圆形 Liquid Glass **`设置` 浮层 (`StudioAppearanceButton` / `StudioAppearancePopover`)** 与 GPU 硬件窗口交叉溶解（`StudioWindowTransition`）。全 5 大侧栏置顶轻量搜索框 **`StudioSidebarSearchField`** + `.buttonStyle(.plain)` 零缩放列表行，内置克制的 **半透明磨砂冰晶 4 幕 22 秒 32-Bit 像素剧情彩蛋 (`StudioPixelSearchEasterEgg`, `60fps`)**：当前激活侧栏搜索框为空且静置 **45 秒**后，覆盖通透磨砂冰面（清晰透出柔和虚化的底层搜索图标与占位文字，配冰蓝边缘辉光、1px 分叉霜晶与斜向冰裂），采用高精 **`1.0pt` 视网膜像素格**、**46 色色相偏移选择性描边 (Sel-Out) 与 4 阶立体明暗**（共 **117 组预编译精灵**）、**冰面镜面倒影**、**`0.5pt` 视网膜对齐 `60fps` 丝滑帧进**与**独立围巾飘动物理**，以严格**左侧滑入 → 起承转合四幕剧情 → 右侧滑出**无缝轮换 **4 部完整 22 秒无声像素冬日短片**（每部 `21.0s` 剧情 + `1.0s` 静雪呼吸，全循环 **`88.0s`**，配原生像素微表情 `!` `?` `★` `♥` `♪` `...`；隐藏态 0% CPU）：① **冰球神助攻大逆转 (`hockey`)**（传球对抗、关键挡射、`λ` 冰球暴射入网与 `★` 庆祝）；② **高山滑雪小插曲 (`skiing`)**（跳台腾空抓板、翻滚摔进雪堆 `?`、抖雪弹起逆袭滑出）；③ **冰洞奇遇 (`fishing`)**（先钓起旧靴子 `?`，随后 `!` 激烈拔河擒获跃桶大蓝鱼）；④ **冬日堆雪人奇遇 (`snowman`)**（滚雪球叠三层、戴帽插胡萝卜，系上红围巾赋予雪人生命并挥手飘出 `♥`）。鼠标/触控板悬停、点击、聚焦或输入时 **180ms 瞬时融散**，绝不吞噬首次点击。 |
| **20 章 120fps 精读专著、内容锚定涂鸦与极简原生双按钮顶栏 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics**、**第 19 章（Free Monad、Tagless Final 与现代效应架构 `effectful`/`Bluefin`）** 与 **第 20 章（GHC 编译管线实战：Core、STG、`foldr`/`build` 列表融合与性能剖析）** 的 **20 章**完整专著（92 节、60 题随堂测验、58 题精练习题；全部 9 份离线数据集经 GHC 9.10 与 Swift `JSONDecoder` 全量验证）。顶栏右上角采用对称的原生 iPadOS 26 圆形 Liquid Glass **双纯图标按钮（`pencil.tip` 涂鸦 + `gearshape` 设置）**，支持**内容锚定、随文滚动零漂移的页面直接涂鸦**（`ReaderLiveDoodleOverlay` + 视口裁切 120fps 持久化墨迹层 `ReaderPersistedInkLayer`，严格锁定文档坐标、原生支持 Apple Pencil 压感与双击切笔 + 手指直接批注、钢笔/荧光笔/整笔橡皮、**2 套默认双主题自适应墨色（黑/红）+ 原生自选 `ColorPicker`**、`书写`/`翻页` 切换、40 步撤销重做及按章原子持久化至 `Application Support/ReaderDoodles/`）。采用**顶部固定搜索栏 + 扁平化原生侧栏**、**1 帧无动画章内跳节 + Indigo 落点高亮脉冲**、24/32 章主题无关 LRU 缓存、冷切章节 60fps 矢量书法 **`chapter_loading_lambda.json`** 加载动效，并聚焦纯净正文精读（移除精读内交互 Lottie 图解干扰，精选保留第 06/11/14 章 3 部 **36 秒慢节奏 1080p 中文三幕「概念精讲短片」**，每幕 12 秒，含图内 `① ② ③` 指向标注与 3 秒静止总结定格）与交互工坊桥接卡。 |
| **每日概念桌面小组件 — 小 / 中 / 大三尺寸 (`HaskellLearningWidgetExtension`)** | 概念闪卡功能专属升格为原生 **iPadOS WidgetKit 桌面小组件扩展**（`com.michaelshu.haskelllearning.ipad.DailyCardWidget`），直接打包全部 **64 张**核心概念卡片（`flashcards.json`）。内置确定性互质步长轮换引擎 **`DailyCardStore`**（`stride = 23`, `gcd(23, 64) == 1`，以本地时区 `startOfDay` 计算日序），数学保证任意相邻两天卡片严格不同且不重复章节、任意连续 64 天完整遍历全部 64 个概念零重复，配合本地午夜 `TimelineProvider` 自动刷新（`.after(tomorrowMidnight)`）。完整适配 **小（`.systemSmall`）+ 中（`.systemMedium`）+ 大（`.systemLarge`）** 三种版式与 `柔白`/`墨夜` 及 Liquid Glass 渲染模式，轻点卡片通过 `haskelllearning://chapter/<id>` 直达主应用对应章节精读。 |
| **归约步进、Reduct 渐进抽象与 4 座 120fps 纯函数交互工坊 (`Reduction Studio` & `InteractivePlaygroundsView`)** | 侧栏采用顶部固定 `StudioSidebarSearchField` + 无缝切换 **`等式归约` \| `交互工坊`** 与 5 分类筛选。**等式归约模式**内置 **18 套**可逐帧推演的 Call-by-Need / 融合 / 效应 / CPS 归约场景（36 变体、198 步），配内联 **Variant 下拉菜单**、`Reduct` 渐隐切换（`图形块` ⇄ `混合` ⇄ `纯代码`）、iPad 横屏双栏工作台（`>= 920pt`）、Alligator Eggs 作用域块与纯净本地态 `观察推演` \| `预测挑战`；采用无闪烁离主线程预构建缓存、邻近场景预热与冷态 **`EditorialLottieLoadingView`** 过渡，且展开 **`原理动态演示`** 抽屉严格锁定上方布局宽度与高度（**0.0pt 零拉伸**）。**交互工坊模式**集成 **4 座** 120fps 触控纯函数仪器（全面移除遗留通关计数与成就弹窗）：① **`Cube Composer`**（5 关高阶函数流水线拼装）；② **`Enso Dataflow`**（硬件级精密推子 `StudioPrecisionScrubber` + 单 `Canvas` 彗星流光与 `Maybe`/`Either` 除零短路）；③ **`Strudel Rhythm`**（标志性 **16 步径向罗盘节拍环**，默认静音的纯 Swift `AVAudioEngine` 合成引擎）；④ **`Strudel Studio`**（**多乐器纯函数编曲工作台**：纯 Swift 实时复音 5 乐器 DSP 合成器 `主奏合成器 / 电钢和弦 / 深沉贝斯 / 氛围弦乐 / 5 声部鼓组`、4 小节 64 步编曲与单节精修/整曲循环、4 种音阶、120fps 单画布钢琴卷帘与和声虚影参考、5 种纯函数组合变换与实时 `stack [...]` Haskell 表达，默认预载示范曲 **《λ 晨光回响》** 及极简节拍/空白画布模板，默认严格静音）。 |
| **单画布 120fps 类型类图谱、GeckoGraph 类型图式 & 零卡顿 Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG，采用 **单一 GPU 加速 `Animatable` `Canvas` 矢量引擎 (`TypeclassUnifiedGraphCanvas`)**（零逐帧分配、全链路 `isFinite`/缩放防崩溃加固、O(1) `SpatialTapGesture` 精准点选与双指锚点缩放惯性滑行）+ 进程级永久 **`TypeclassLayoutCache`** 与 O(1) 邻接预索引字典。侧栏将搜索、子模式与簇筛选置顶于 `List` 之上（130ms 防抖预小写索引检索、零输入期自动跳选、纯平面 `.buttonStyle(.plain)` 行），实现 120fps 滑动与检索。融入 **GeckoGraph (2024) 视觉类型语言 (`GeckoTypeSignatureDiagram`)** 与纯净无成就干扰的 **20 道 Typed Holes 推导台**（后台异步预热 + 冷静内联类型匹配反馈）。 |
| **Hackage 速查 (`Hackage Explorer`)** | 纯哑光雕塑感类型签名主舞台（`StudioCanvasBackdrop`），顶部固定搜索框与滑移式范围切换（`精选 / 全量 / 生态包`）+ 主题无关预高亮签名板，涵盖 **62 个**精选现代生产生态签名 + 离主线程预小写 ASCII 快路径 **`PreindexedHackageSearch`**（`<2ms` 检索 **13,336 条签名 / 1,500 包** 离线全量索引，180ms 防抖且输入期间零详情重建）。 |
| **实战模式 (`FP Patterns`)** | **18 篇**生产级纯函数式架构模式速查（含 `Tagless Final`、`bracket`/`MonadUnliftIO`、`Data.Vector` 流融合与 `HKD`），顶部固定搜索与分类筛选（预小写索引 + 130ms 防抖，输入期间零详情跳变）与 `.buttonStyle(.plain)` 120fps 侧栏，配合宽屏（`>= 980pt`）并排 / 竖屏堆叠的雕塑感 **反模式 vs. 地道写法** 主题无关静谧三色语法对照板。 |
| **Apple Pencil 独立演算板 (`PencilKit`)** | 按章节异步持久化的原生 `PKCanvasView` 独立演算板，与阅读器内联涂鸦互补，规范管理单一 `PKToolPicker` 生命周期，配备纸面底纹切换（`空白 / 点阵 / 方格`）、撤销重做与 PNG 导出。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口、haskelllearning:// 深度链接路由与自适应外观容器
│   └── RootShellView.swift           # 唯一根级 NavigationSplitView、120fps 液态弹性 5 模式胶囊、交错后台预挂载与单共享 Metal 背景
├── Shaders/
│   └── StudioShaders.metal           # 自定义纯哑光 iOS 17+ [[ stitchable ]] Metal 着色器（纸纹、建筑平直洗染）
├── LottieEngine/
│   ├── LottieModel.swift             # 零第三方依赖轻量 Lottie JSON 模型与异步缓存
│   ├── LottieEvaluator.swift         # 双主题自适应 Canvas 矢量路径求值器
│   └── LottiePlayerView.swift        # 暂停态零 TimelineView、自动离屏暂停的原生 Lottie 视图
├── Theme/
│   ├── EditorialTheme.swift          # 2+1 极简双主题调色板、动态 EditorialAdaptiveColors、全局 studioFontScale 与弹簧动效体系
│   └── EditorialComponents.swift     # 哑光 Metal 表面、动态主题无关语法高亮与 Markdown 缓存、60fps 1.0pt 32-Bit 磨砂 4×22 秒像素剧情搜索彩蛋与共享控件
├── Models/
│   ├── CurriculumModels.swift        # 全部 9 份离线 JSON 模型、PrecomputedTypeclassLayout 与 PreparedTypedHole 预渲染模型
│   └── AppStateStore.swift           # @Observable 全局状态（5 模式导航、章节进度/书签/专注阅读与异步持久化，零 XP 冗余）
├── Services/
│   └── CurriculumRepository.swift    # 后台解码、O(1) 预索引字典、启动后交错预热（Typeclass/Typed Holes/Hackage 全量索引）与异步检索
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

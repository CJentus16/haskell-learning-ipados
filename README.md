# λ Haskell — iPadOS 原生交互式学习工作室

> **原生 iPadOS 纯函数式 Haskell 精读专著与交互实验工作室** — 专为 **iPadOS 17.0+**（兼容 **iPadOS 26 Liquid Glass**）与 **Xcode 26.6** 打造的零第三方依赖原生 SwiftUI 应用，全离线编译运行，全链路 60/120Hz 流畅体验。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与原生 iPadOS 交互体验 |
| :--- | :--- |
| **原生单侧栏工作室主壳与触控 HUD (`RootShellView`)** | 全应用唯一根级 `NavigationSplitView`（彻底告别嵌套双侧栏）+ 顶部居中悬浮 **Liquid Glass 模式切换胶囊**（iPadOS 26 `.glassEffect()`，iPadOS 17–18 `.regularMaterial` 优雅降级，并随宽度自动适配为标签胶囊 / 图标胶囊 / 下拉菜单）。主工作区内置非阻塞底部悬浮 **Raycast 质感 HUD 提示胶囊 (`StudioHudToastView`)** 与轻量原生 **`StudioHaptics`** 触觉引擎，对主题/字号切换、专注阅读、收藏书签、书摘高亮与 `+XP` 成就提供即时而不打断心流的触控反馈。 |
| **自研 Metal 着色器与曜石暗黑设计系统 (`StudioShaders.metal`, `EditorialTheme`)** | 克制的建筑级 iOS 17+ `[[ stitchable ]]` 自定义 Metal 着色器编译入 `default.metallib`：`studioPaperGrain`（静态画布微纸纹/曜石纹理）、`architecturalField`（零圆形靶环的平直定向环境色调洗染）、`spectralSheen`（120fps 运动驱动卡片翻转/拖拽线性斜向折射光泽，静止态零雾面眩光）。全应用采用 **`柔白` `#FAF9F6` / `墨夜` `#0B0D11` 雕塑级曜石分层** 与 **靛青 / 珊瑚玫红 / 翡翠青** 三色阶，配套面向 `#0E1117` 深色代码井校准的精品 **Haskell 语法高亮**（全部 token 严格满足 WCAG ≥5.0:1）；`StudioAppearanceButton`（双主题 + **`A- / 标准 / A+` 全局字号**）通过根级 `@Environment(\.studioFontScale)` 实时驱动全部 6 个模块与侧栏缩放，配合 `EditorialFluidDisclosure` 柔顺弹簧折叠动效、`EditorialShakeEffect` 温和错误反馈、`EditorialSegmentedProgressTrack` 分段进度轨与无冗余复制按钮的 2.5pt 竖轨代码块。 |
| **18 章沉浸式精读专著与穿插检查点 (`Reader`)** | 覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics 生产工程模式** 的 18 章（84 节、54 题随堂测验、52 题精练习题；全部 9 份离线课程数据集均经过 GHC 9.10 / `base 4.20` 数学法则、类型签名、预期输出与 Swift `JSONDecoder` 全量技术审计）。融合 **Apple Books** 阅读体验（一键专注阅读模式平滑隐藏侧栏、篇章开篇弹簧垂落朱红丝带书签、由隔离 `ReaderScrollState` 驱动的 120fps 底部悬浮阅读定位胶囊 `AppleBooksReadingFolioPill` 实时显示当前节次与剩余阅读时长并支持轻点弹出分段跳转浮层、以及要点与引言的暖琥珀书摘高亮）与 **Brilliant.org** 主动学习理念（第 2 节后即刻穿插首道随堂检查点，支持温和抖动 + 苏格拉底引导提示、`+20 XP` 奖励与侧栏 5 阶段学习动量路径卡片）；配套章节内嵌默认静止的 **`EditorialConceptMediaCard`**（Manim 720p 短片按需点播播放 + 零空闲 `TimelineView` 的自研原生 Lottie 交互图解）。 |
| **归约步进与预测挑战工作室 (`Reduction Studio`)** | **14 套**可逐帧推演的 Call-by-Need 惰性求值与 Thunk 共享归约场景（28 变体、159 步），支持 **`观察推演` \| `预测挑战`** 双模式一键切换。观察模式提供凹陷式数学推演主舞台（2.5pt 语义左轨 + 高亮 `redex ⟹ contractum` 与堆状态）、单行步进控制栏与默认折叠的 Manim/Lottie 原理演示抽屉；**预测挑战模式**隐藏下一步规约剧透（`redex ⟹ ? · 待预测`），展示后台预计算的 3 张触控预测卡，答错给予温和抖动与规则提示，答对以苍翠动效推进并奖励 `+15 XP`。 |
| **类型类图谱 & 0ms Typed Holes (`Typeclass Studio`)** | 100% 全幅无右栏交互式 **24 节点 / 5 簇 / 26 边** Typeclassopedia DAG 星图（后台一次性预计算 `ALL` 与各簇 Sugiyama 布局；零圆形靶环，采用随画布同步平移缩放的世界空间无限建筑制图点阵；Apple Freeform / Maps 级相机物理：`.scaleEffect(anchor: .topLeading)` 先于 `.offset`，1:1 跟手无动画实时拖拽、双指锚点精准捏合缩放、自然阻尼惯性滑行）+ 底部悬浮 **Spatial Specimen Card**、自适应 **Camera Control Pill** 与原生空间 `.sheet` 详情抽屉 + **15 道 0ms 瞬切交互式 Typed Holes 类型推导挑战**（配备 15 段分段掌握进度轨、温和错误引导提示、`+25 XP` 与「下一道空洞 →」动量按钮，启动时后台预构建 `PreparedTypedHole` 实现零主线程解析卡顿）。 |
| **Hackage 速查 (`Hackage Explorer`)** | 雕塑感类型签名主舞台（`StudioCanvasBackdrop` + `SpectralSheenOverlay`），涵盖 **62 个**精选现代生产生态签名（`base`、`containers`、`text`、`bytestring`、`vector`、`mtl`、`stm`、`async`、`aeson`、`megaparsec`、`optics`、`servant`、`effectful`、`hedgehog` 等，附复杂度、示例与易错提示）+ 130ms 防抖后台预索引检索的 **13,336 条签名 / 1,500 包** 离线全量索引，并结合 `StudioHaptics` 与 HUD 反馈提升触控检索手感。 |
| **实战模式 (`FP Patterns`)** | **14 篇**生产级纯函数式架构模式速查，非对称银靛金属渐变专著大序号开篇 + 宽屏（`>= 980pt`）并排 / 竖屏全宽堆叠的雕塑感 **反模式（暗玫曜石 `#191216` / `#FB7185`）vs. 地道写法（翠墨曜石 `#0E1A18` / `#34D399`）** 代码对照板（内置凹陷行号边栏、顶部微光描边与精品暗黑 Haskell 语法高亮），搭配双栏雕塑感 `工程痛点` / `解法原理` 剖析面板，涵盖 Smart Constructors、Parse Don't Validate、ReaderT 架构、DList、Zipper、STM 事务、GADT 状态机与 CPS 去函数化。 |
| **概念卡片与卡片样式工坊 (`Flashcards`)** | **54 张**覆盖全部 18 章的纯触控间隔复习记忆卡片，内置原生交互式 **卡片样式工坊 (`FlashcardStyleStudioSheet`)**，支持实时 3D 可翻转预览与持久化定制 **5 套精选纸卡材质**（`典籍素笺 / 墨曜黑金 / 靛蓝星辰 / 翠玉竹简 / 暖陶手稿`，全套双主题 WCAG ≥4.5:1）、**3 种排版气质**（`书志衬线 / 瑞士无衬线 / 代码等宽`）、**3 种圆角轮廓**（`微圆角 / 典籍圆角 / 锐角`）、**4 种矢量卡面暗纹**（`纯净 / λ 暗纹 / 制图格栅 / 瑞士角标`）与 **运动驱动 Metal 折射光泽开关**；三区定高舞台 + 正反面独立内滚架构彻底杜绝底部操作栏遮挡，融合 **3D 实体叠卡景深**、**跟手拖拽切卡与下层卡片实时浮升物理**、加权 3D 书页翻转、分段掌握进度轨、连胜统计与 `+10 XP` 掌握 HUD 激励。 |
| **Apple Pencil 推导演算板 (`PencilKit`)** | 按章节异步持久化的原生 `PKCanvasView` 手写演算板，规范管理单一 `PKToolPicker` 生命周期，支持空白 / 点阵 / 方格底纹、撤销重做与 PNG 导出。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口与自适应外观容器
│   └── RootShellView.swift           # 唯一根级 NavigationSplitView、悬浮 Liquid Glass 模式胶囊、工作区 HUD 浮层与 Compact TabView
├── Shaders/
│   └── StudioShaders.metal           # 自定义 iOS 17+ [[ stitchable ]] Metal 着色器（纸纹、建筑平直洗染、斜向折射光泽）
├── LottieEngine/
│   ├── LottieModel.swift             # 零第三方依赖轻量 Lottie JSON 模型与异步缓存
│   ├── LottieEvaluator.swift         # 双主题自适应 Canvas 矢量路径求值器
│   └── LottiePlayerView.swift        # 暂停态零 TimelineView、自动离屏暂停的原生 Lottie 视图
├── Theme/
│   ├── EditorialTheme.swift          # 曜石暗黑/柔白双主题调色板、FlashcardCardStyle/ResolvedPalette、全局 studioFontScale 与弹簧动效曲线
│   └── EditorialComponents.swift     # Metal 表面、精品 Haskell 语法高亮、StudioHudToastView、StudioHaptics、EditorialShakeEffect 与分段进度轨
├── Models/
│   ├── CurriculumModels.swift        # 全部 9 份离线 JSON 模型、PrecomputedTypeclassLayout 与 PreparedTypedHole 预渲染缓存模型
│   └── AppStateStore.swift           # @Observable 全局状态、学习动量（XP/连胜/保护/检查点）、自定义卡片样式与异步持久化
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

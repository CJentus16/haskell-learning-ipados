# λ Haskell — iPadOS 原生交互式学习专著

> **世界级纯函数式 Haskell 中文精读专著与交互实验平台** — 专为 **iPadOS 17.0+** 与 **Xcode 26.6** 打造的原生 SwiftUI 应用（零外部第三方包依赖，全离线编译与运行，全链路 60/120Hz 流畅度优化）。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与交互体验 |
| :--- | :--- |
| **18 章精读专著 (`Reader`)** | 完整覆盖从入门基础、类型系统、惰性与折叠、Functor/Applicative/Monad 到 **Monad Transformers (`mtl`/ReaderT)**、**Thunk 与空间泄漏**、**STM/async 并发**、**GADTs/Type Families/Optics 生产工程模式** 的 18 章（84 节、54 题随堂测验、52 题精练习题）。采用 *Warm Paper（暖纸）* 与 *Deep Ink（深墨）* 出版级双主题、72ch 黄金行宽、O(n) 缓存语法高亮、等式推导步进与 Apple Pencil 演算笔记。 |
| **归约步进实验室 (`Reduction Lab`)** | **14 套**可逐帧推演的 Call-by-Need 惰性求值与 Thunk 共享归约场景（28 变体、161 步），预计算语法高亮与 `redex ⟹ contractum` 可视化对比，配备 GPU 合成步进滑轨与单舞台数学动效放映厅（3 部 Manim 短片 + 7 套按需播放 Lottie 矢量图板）。 |
| **类型类图谱 & Typed Holes (`Typeclass Graph`)** | 动态层级 DAG 自动布局的 **24 节点 / 5 簇 / 26 边** Typeclassopedia 交互图谱（零重叠布局 + 单 `Canvas` 贝塞尔边渲染 + 纯 GPU 缩放/拖曳与超类/子类脉络高亮）+ **15 道交互式 Typed Holes 类型推导挑战**，逐步展开 GHC 约束统一过程。 |
| **Hackage 速查 (`Hackage Explorer`)** | **62 个**精选现代生产生态签名（覆盖 `base`、`containers`、`text`、`bytestring`、`vector`、`mtl`、`stm`、`async`、`aeson`、`megaparsec`、`optics`、`servant`、`effectful`、`hedgehog` 等，附时间复杂度、示例与避坑提示）+ 后台预索引防抖检索的 **13,336 条签名 / 1,500 包** 离线索引。 |
| **实战模式 (`FP Patterns`)** | **14 篇**生产级纯函数式架构模式速查（反模式 vs. 地道 Haskell 对比），涵盖 Smart Constructors、Parse Don't Validate、ReaderT 架构、DList、Zipper、STM 事务、GADT 状态机与 CPS 去函数化。 |
| **概念卡片 (`Flashcards`)** | **54 张**覆盖全部 18 章的间隔复习与核心类型签名记忆卡片，GPU 合成 3D 翻卡动效与分阶段掌握度追踪。 |
| **统一编辑室目录系统 (`EditorialCatalog*`)** | 精读、归约、类型类图谱、Hackage、实战模式与卡片全线共享一套原生 iPadOS 目录组件（304pt folio 侧栏、3pt 激活书签条、统一搜索/筛选条、紧凑分屏目录弹层），配合保活懒加载工作区切换零卡顿。 |
| **Apple Pencil 推导演算板 (`PencilKit`)** | 按章节异步持久化的原生 `PKCanvasView` 手写草稿板，支持网格/纸纹/深墨底纹，随时手写 λ-演算、类型推导树与交换图。 |
| **零空转 Lottie 引擎 (`LottieEngine`)** | 自研零依赖 SwiftUI `Canvas` Bodymovin v5 引擎：静止/隐藏/切页时零 `TimelineView` 唤醒，播放时异步栅格化并自动随 Paper/Ink 主题与「减弱动态效果」适配；亦预留 `#if canImport(Lottie)` 条件编译接口。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口与硬件键盘快捷键命令
│   └── RootShellView.swift           # iPadOS 自适应 NavigationSplitView / TabView 与保活工作区主壳
├── Theme/
│   ├── EditorialTheme.swift          # Warm Paper / Deep Ink 静态预计算调色板、Dynamic Type 字体与动效曲线
│   └── EditorialComponents.swift     # 统一 EditorialCatalog* 目录体系、O(n) 缓存语法高亮、CodePlateView、PitfallCalloutView
├── Models/
│   ├── CurriculumModels.swift        # 全部 9 份离线课程、图谱与索引 JSON 的弹性 Codable 模型
│   └── AppStateStore.swift           # @Observable 全局状态与防抖异步 UserDefaults 持久化
├── Services/
│   └── CurriculumRepository.swift    # 后台解码、O(1) 预索引字典与离线 Hackage 异步检索
├── LottieEngine/
│   ├── LottieModel.swift             # 预索引图层查找表的 Bodymovin v5 模型
│   ├── LottieEvaluator.swift         # 零堆分配标量/点插值、路径求值与主题色彩重映射
│   └── LottiePlayerView.swift        # 离屏自动暂停、按需播放的原生 SwiftUI Lottie 图板
├── Features/                         # 各业务模块（Reader, Reduction, Typeclass, Hackage, Mastery）
├── Resources/
│   ├── Data/                         # 9 份离线课程、图谱、模式、闪卡与 Hackage 索引 JSON
│   ├── Lottie/                       # 7 套自定义 Bodymovin JSON 动效
│   └── Media/                        # 3 部 Manim 教学动画 MP4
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
> 若新增或移动了 `.swift` 文件，可运行 `python3 scripts/generate_xcodeproj.py` 自动重新同步 `HaskellLearning.xcodeproj`，随后运行 `python3 scripts/verify_swift_project.py` 进行全量静态审计。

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

- **自适应多任务**：Regular 宽度（全屏、Split View、Stage Manager）采用 `NavigationSplitView` + 统一 304pt 目录工作区；Compact 宽度（Slide Over & 1/3 Split View）无缝切换为底部 4-Tab `TabView` 与目录弹层。
- **多窗口**：支持 Stage Manager 自由缩放与独立章节精读窗口并排对照。
- **指针与辅助功能**：全组件支持 `.hoverEffect(.highlight)`、右键 `.contextMenu`、跨应用 `.draggable`、Dynamic Type、VoiceOver、Increase Contrast、Bold Text 与 Reduce Motion。

长按外接键盘 **`Cmd (⌘)`** 即可呼出 iPadOS 原生快捷键浮层：

| 快捷键 | 功能说明 |
| :--- | :--- |
| `⌘ + 1` ~ `⌘ + 6` | 在 6 个核心工作区之间瞬时切换（精读 / 归约步进 / 类型类图谱 / Hackage 速查 / 实战模式 / 概念卡片） |
| `⌘ + [` / `⌘ + ]` | 切换至上一章 / 下一章精读 |
| `⌘ + T` | 在 **暖纸 Paper** 与 **深墨 Ink** 主题间切换 |
| `⌘ + ⇧ + P` | 打开 / 关闭当前章节的 Apple Pencil 推导演算板 |
| `⌘ + ⇧ + O` | 在独立窗口中并排打开当前精读章节 |

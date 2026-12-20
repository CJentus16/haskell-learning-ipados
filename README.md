# λ Haskell — iPadOS 原生交互式学习专著

> **Learn You a Haskell for Great Good!** 中文精读专著与函数式交互实验平台 — 专为 **iPadOS 17.7.8+** 与 **Xcode 26.6** 打造的原生 SwiftUI 应用（零外部第三方包依赖，开箱离线编译与运行）。

---

## 核心架构与功能亮点 / Architecture & Highlights

| 模块 | 内容与交互体验 |
| :--- | :--- |
| **14 章精读专著 (`Reader`)** | 完整覆盖 LYAH 14 章中文精读，采用 *Warm Paper（暖纸）* 与 *Deep Ink（深墨）* 出版级双主题排版、72ch 黄金阅读行宽、命令式 vs. Haskell 代码对比、等式推导步进、易错点警示条（Pitfall Callout）、GHC 扩展速览、章节随堂测验与 Apple Pencil 演算笔记。 |
| **归约步进实验室 (`Reduction Lab`)** | 8 套可逐帧推演的 Call-by-Need 惰性求值与 Thunk 共享归约场景（支持高亮 Redex、步进控制、堆内存注解与一键送入 GHCi 验证），内置 **3 部高清 Manim 教学动画**与 **7 套自研 ProMotion Lottie 交互动效图板**。 |
| **类型类图谱 & Typed Holes (`Typeclass Graph`)** | 17 节点 Typeclassopedia 代数层级交互图谱（支持缩放/拖曳与超类/子类高亮追踪）+ **11 道交互式 Typed Holes 类型推导挑战**，逐步展开 GHC 约束统一（Unification）过程。 |
| **H-99 练习场 (`H-99 Arena`)** | 内置 **88 道**经典 *Ninety-Nine Haskell Problems* 中文导览题库，支持分类/难度筛选、代码草稿自动持久化、思路与签名提示、多变体参考题解以及直接调用 GHCi 运行验证。 |
| **实战模式 (`FP Patterns`)** | **8 篇**生产级纯函数式架构模式速查（Anti-Pattern 反模式 vs. Idiomatic Haskell 地道写法），覆盖新类型防错、智能构造器、代数状态机与无异常错误处理。 |
| **概念卡片 (`Flashcards`)** | **36 张**间隔复习与核心类型签名记忆卡片，记录掌握进度（新卡片 / 重练 / 良好 / 已掌握），支持一键在 GHCi 校验。 |
| **双引擎 GHCi 工作台 (`GHCi Workbench`)** | 优先调用官方 `play.haskell.org` (GHC 9.10.1) 进行真实编译求值与 `:t` / `:k` 类型推导；断网或超时 5 秒内自动无缝回退至原生 `JavaScriptCore` 驱动的离线 Haskell 解释器（`ghci-offline-core.js`），支持常驻右侧 `.inspector` 侧栏或独立多窗口运行。 |
| **Hackage 速查 (`Hackage Explorer`)** | 精选 `base` 核心函数签名 + 按需懒加载的完整 Hackage 索引（`hackage_index.json`），支持按符号名、类型签名片段与分类检索。 |
| **Apple Pencil 推导演算板 (`PencilKit`)** | 按章节持久化的原生 `PKCanvasView` 手写草稿板，配合纸纹/深墨网格底纹，随时在旁手写 λ-演算、类型推导树与函子交换图。 |
| **零依赖 ProMotion Lottie 引擎 (`LottieEngine`)** | 自研 SwiftUI `TimelineView` + `Canvas` Bodymovin v5 矢量动效渲染引擎，支持 60/120Hz ProMotion、三次贝塞尔缓动、Trim Path、Paper/Ink 主题自动重映射与「减弱动态效果」静态代表帧；亦预留 `#if canImport(Lottie)` 条件编译接口。 |

---

## 目录结构 / Project Layout

```text
HaskellLearning/
├── App/
│   ├── HaskellLearningApp.swift      # @main 多窗口场景入口与快捷键命令
│   └── RootShellView.swift           # iPadOS 自适应 NavigationSplitView / TabView 主壳
├── Theme/
│   ├── EditorialTheme.swift          # Warm Paper / Deep Ink 调色板、Dynamic Type 字体与按钮样式
│   └── EditorialComponents.swift     # CodePlateView、PitfallCalloutView、CelebrationToastBanner
├── Models/
│   ├── CurriculumModels.swift        # 全部 10 份课程与题库 JSON 的 Codable 模型
│   └── AppStateStore.swift           # @Observable 全局状态与 UserDefaults 持久化
├── Services/
│   ├── CurriculumRepository.swift    # 异步课程加载与 O(1) 索引缓存
│   └── HaskellRuntimeService.swift   # Actor 隔离的双层 GHCi 运行时 (Playground + JSC 离线)
├── LottieEngine/
│   ├── LottieModel.swift             # Bodymovin v5 弹性 Codable 模型
│   ├── LottieEvaluator.swift         # 关键帧插值、CoreGraphics 路径求值与主题色彩重映射
│   └── LottiePlayerView.swift        # ProMotion LottieAnimationView & 交互动效图板
├── Features/                         # 各业务模块 SwiftUI 视图（Reader, ReductionLab, Typeclass, H99, GHCi, Hackage, Patterns, Flashcards, Pencil）
├── Resources/
│   ├── Data/                         # 10 份离线课程、图谱、题库与索引 JSON
│   ├── JS/ghci-offline-core.js       # 离线 HM 类型推导与惰性求值引擎
│   ├── Lottie/                       # 7 套自定义 Bodymovin JSON 动效
│   └── Media/                        # 3 部 Manim 教学动画 MP4
├── Assets.xcassets/                  # 1024×1024 AppIcon 与 AccentColor
└── Info.plist                        # 多任务 Split View、Stage Manager 多窗口、全方向与指针支持
```

---

## 使用 Xcode 26.6 编译并部署到 iPad（iPadOS 17.7.8）

本工程**零外部 Swift Package Manager 依赖**，可直接在离线 macOS 环境下通过 **Xcode 26.6** 秒级编译并安装至实体 iPad（支持 iPadOS 17.0 ~ 17.7.8 及更高版本）。

### 1. 打开工程
```bash
open HaskellLearning.xcodeproj
```
> 若你新增或移动了 `.swift` 文件，可运行 `python3 scripts/generate_xcodeproj.py` 自动重新同步 `HaskellLearning.xcodeproj`，随后运行 `python3 scripts/verify_swift_project.py` 进行全量静态审计。

### 2. 配置签名（Signing & Capabilities）
1. 在左侧项目导航器中选中根节点 **`HaskellLearning`** → 选择 Target **`HaskellLearning`** → 切换到 **Signing & Capabilities** 标签页。
2. 勾选 **Automatically manage signing**。
3. 在 **Team** 下拉菜单中选择你的个人 Apple ID（免费个人开发者账号即可部署至自己的 iPad）或付费 Apple Developer Team。
4. 若提示 Bundle Identifier 冲突，将 `com.michaelshu.haskelllearning.ipad` 修改为你专属的反向域名（例如 `com.yourname.haskelllearning.ipad`）。

### 3. 开启 iPad 开发者模式并连接真机
1. 使用 USB-C / Lightning 数据线将 iPad（iPadOS 17.7.8）连接至 Mac，并在 iPad 弹窗中轻点 **「信任此电脑」**。
2. 在 iPad 上打开 **设置 → 隐私与安全性 → 开发者模式**，开启后按提示重启设备。
3. 在 Xcode 顶部工具栏的设备选择器中选中你的 iPad（支持 USB 或同一局域网下的 Wi-Fi 无线调试）。
4. 按下 **`Cmd + R`** 编译并运行！首次安装后如系统提示「不受信任的开发者」，前往 iPad **设置 → 通用 → VPN 与设备管理** 信任对应开发者证书即可打开。

### 4. 构建配置说明
- **Xcode 版本**: 26.6（`LastUpgradeCheck = 2660`）
- **最低系统版本**: `IPHONEOS_DEPLOYMENT_TARGET = 17.0`（完美兼容 iPadOS 17.7.8）
- **设备形态**: `TARGETED_DEVICE_FAMILY = "2"`（纯正 iPad 原生体验）
- **Swift 语言模式**: `SWIFT_VERSION = 5.0`（避免 Xcode 26 严苛并发模式报错，同时完整启用 `@Observable` 与 Swift Concurrency）
- **可选 `lottie-ios` SPM 说明**: 默认使用内置零依赖 `LottieEngine` 渲染所有 7 套动效，无需联网下载任何依赖。如希望切换至 Airbnb 官方 `lottie-ios` 包，可直接在 Xcode 通过 *Package Dependencies* 添加 `https://github.com/airbnb/lottie-ios.git`，代码中的 `#if canImport(Lottie)` 钩子会自动识别。

---

## iPadOS HIG 适配与硬件键盘快捷键

本应用严格遵循 Apple iPadOS Human Interface Guidelines：
- **自适应多任务**：Regular 宽度（全屏、2/3 & 1/2 Split View、Stage Manager）使用 `NavigationSplitView` + 原生右侧 `.inspector`；Compact 宽度（Slide Over & 1/3 Split View）无缝切换为底部 `TabView` 与目录/GHCi 弹层，所有 8 大模块 100% 可达。
- **多窗口与外接显示器**：支持 Stage Manager 自由缩放与多场景实例（可同时打开「独立 GHCi 工作台」与「独立章节精读窗口」并排对照）。
- **指针与触控板**：所有按钮与卡片均配备 `.hoverEffect(.highlight)`、右键 `.contextMenu` 与跨应用 `.draggable` 代码拖放。
- **辅助功能**：完整支持 Dynamic Type 动态字体、VoiceOver 标签、Increase Contrast（高对比度实时重算调色板）、Bold Text 以及 Reduce Motion（减弱动态效果）。

长按外接键盘 **`Cmd (⌘)`** 键即可随时呼出 iPadOS 原生快捷键提示浮层（不占用任何系统保留快捷键如 `Cmd+H` / `Cmd+Tab` / `Cmd+Space` / `Cmd+W`）：

| 快捷键 | 功能说明 |
| :--- | :--- |
| `⌘ + 1` ~ `⌘ + 8` | 在 8 个核心学习与工具模式间快速切换（精读 / 归约 / 图谱 / H-99 / 模式 / 卡片 / GHCi / Hackage） |
| `⌘ + [` / `⌘ + ]` | 切换至上一章 / 下一章精读 |
| `⌘ + T` | 在 **暖纸 Paper** 与 **深墨 Ink** 主题间切换 |
| `⌘ + ⇧ + G` | 展开 / 收起右侧原生 GHCi Inspector 侧栏 |
| `⌘ + ⇧ + P` | 打开 / 关闭当前章节的 Apple Pencil 推导演算板 |
| `⌘ + ⇧ + N` | 新建独立的 **GHCi 独立工作台** 多任务窗口 |
| `⌘ + ⇧ + O` | 在独立窗口中并排打开当前精读章节 |
| `⌘ + Return` | 在 GHCi 编辑器内直接执行当前表达式 / 类型查询 |

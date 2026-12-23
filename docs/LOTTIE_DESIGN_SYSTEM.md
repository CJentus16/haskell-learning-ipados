# Haskell Learning iPadOS — Lottie 设计系统与防漂移规范（SSOT）

> **文档定位**：本规范是仓库内所有未来 Lottie 矢量动效资产、渲染引擎演进与 UI 接入的**唯一事实来源（Single Source of Truth, SSOT）**。
> **适用范围**：`HaskellLearning/Resources/Lottie/*.json`、`HaskellLearning/LottieEngine/`、全系统 5 大工作区与 `scripts/verify_lottie_style.py` 自动化门禁。
> **治理基线**：基于对 `HaskellLearning/Theme/EditorialTheme.swift`、`HaskellLearning/LottieEngine/{LottieModel,LottieEvaluator,LottiePlayerView}.swift`、既有 10 个 Lottie JSON 及全系统 5 大工作区 + WidgetKit 的实证审计建立。

---

## 1. 设计哲学与核心原则（Swiss Monograph Kinetic Ink）

### 1.1 视觉锚定：2+1 建筑极简语言
本应用遵循 Dieter Rams / Linear / Apple Studio 风格的 **Swiss Monograph Kinetic Ink（瑞士专著动态墨迹）** 美学体系，严格锚定 `EditorialTheme.swift` 的 **2+1 建筑色彩纪律**：

- **92% 建筑中性色**：以宣纸柔白（`canvas` `#FAF9F6` / `folio` `#FFFFFF`）与黑曜墨夜（`#0B0D12` / `#171C28`）为画布基底，以纯墨（`ink`）与石墨次墨（`secondaryInk`）承载核心几何与符号笔画。
- **1 个标志性主强调色**：唯一品牌主色为 **Studio Indigo**（`accent` 柔白 `#2B4ACB` / 墨夜 `#7C9BFF`），承担视觉焦点、交互触发与书法笔画主轨迹。
- **克制功能语义色**：仅在存在真实计算/教学语义时引入 **Jade（已验证 / 范式 / 严格 O(1)）**、**Vermilion（活跃 Redex / 陷阱 / 泄漏）** 或 **Archival Brass-Amber（典藏标注）**。
- **产品红线同步继承**：零 XP / 连击 / 彩带游戏化、零复制按钮、零玻璃反光或靶心特效、零 Reader 正文内交互式 Lottie 图板（精读区 6 部 Manim 1080p `.mp4` 高清概念视频永久保留）。

### 1.2 「既有冻结、增量治理」原则
为避免历史资产回归或无效翻工，仓库执行严格的**双轨生命周期边界**：

- **既有资产严格冻结（`legacy-frozen`）**：现有 `HaskellLearning/Resources/Lottie/` 下全部 **10 个 Lottie JSON** 与 **5 个既有 Swift Lottie 封装组件**（详见 §2 与 §7 Tier A）永久冻结、**严禁重设计或擅自覆盖**；`scripts/lottie_registry.json` 记录其 SHA-256 指纹，由 CI 门禁守护不可篡改。
- **增量资产强制治理（`v2-governed`）**：自本规范生效起，任何新增 Lottie 资产必须标记为 `v2-governed`，无条件满足本规范全部色板、尺寸、曲线、性能与无障碍约束。

### 1.3 五条不可妥协的设计铁律

| # | 设计铁律 | 硬性落地标准 |
|---|---|---|
| **1** | **纯矢量制图笔文法** | 仅允许 `ty:4` 几何/贝塞尔笔画；全部描边强制圆头圆角（`lc=2`, `lj=2`, `ml=4`）；优先使用 `tm`（Trim Paths）书写感动画；圆角矩形对齐 `StudioRadius`（`6 / 10 / 14 / 18 / 999`）`.continuous` 连续曲率。 |
| **2** | **零装饰噪音与禁色红线** | **零阴影、零渐变（禁 `gf`/`gs`）、零玻璃反光、零靶心/炫技抖动**；严禁 `violet` / 霓虹紫 / 品红 / 高饱和青；严禁使用纯黑 `#000000`（主墨必须用 `#16171B`）。 |
| **3** | **A10X 120Hz `0.0%` 闲置 CPU** | 概念图板默认静止（`isPlaying: false`）；微动效与状态徽章强制 `.playOnce` 播完即冻结或卸载；加载标仅在异步耗时 `> 140ms` 期间挂载 `.loop`、就绪瞬间卸载；暂停/不可见/离页时**零 `TimelineView`**。 |
| **4** | **强制 `reduceMotion` 非空静态帧** | 每个资产必须声明代表性关键帧 `staticProgress ∈ [0.0, 1.0]`，并在该帧确保至少 1 个可见形状图层不透明度 `> 10%`，使开启「减弱动态效果」或默认暂停态永不出现空白占位。 |
| **5** | **8 道自动化防漂移门禁 0 报错** | 所有资产必须登记至 `scripts/lottie_registry.json`，并 100% 通过 `python3 scripts/verify_lottie_style.py` 全部 8 道门禁（`0 [FAIL]`）方可合入代码库。 |

---

## 2. 现有 Lottie 视觉与动效 DNA 基线（Frozen Legacy vs Modern Studio）

对 `HaskellLearning/Resources/Lottie/` 下全部 10 个既有 JSON 的逆向测绘证实，所有文件均共享以下工程不变式：
`v="5.7.4"`、`fr=60`、`ip=0`、仅 `ty=4` 图层、`parents=0`、`assets=0`、`markers=0`、`lc=2`、`lj=2`、`ml=4`、零路径形变（path morph）、零斜切（skew）、零未支持字段，且 14/14 色值 100% 精确命中 `LottieThemeAdapter` 的 O(1) 颜色查找表。

### 2.1 既有 10 个冻结素材全景测绘表

| 文件名（`Resources/Lottie/`） | 体积 | 画布（宽高比） | 帧数（时长） | 图层 | Shape 统计（`gr/tr/st/fl/sh/el/tm/rc`） | 描边线宽（pt） | 圆角（pt） | 色板簇 | 当前调用点与状态 |
|---|---:|---|---:|---:|---|---|---|---|---|
| `fold_reduction_flow.json` | 32.68 KB | `640×360` (16:9) | `0–240` (4.00s) | 22 | `42/42/30/25/16/10/13/16` (3 dash) | `1.4–3.2` | `5, 10, 18, 19, 21, 23` | **Cluster A** (11 色) | Manifest + `ReductionLabView` (`fold-*`) · 冻结活跃 |
| `zipper_tree_focus.json` | 20.16 KB | `640×360` (16:9) | `0–240` (4.00s) | 7 | `36/36/22/26/8/19/2/9` (2 dash) | `1.4–3.4` | `2, 2.5, 3, 12, 14, 18` | **Cluster A** (11 色) | Manifest + `ReductionLabView` (`adt-zipper`) · 冻结活跃 |
| `functor_applicative_monad.json` | 19.57 KB | `640×360` (16:9) | `0–300` (5.00s) | 12 | `23/23/17/15/7/5/3/11` (2 dash) | `1.5–3.0` | `3, 14, 18, 20, 22, 24, 28` | **Cluster A** (10 色) | Manifest + `ReductionLabView` (`applicative-*`/`monad-*`) · 冻结活跃 |
| `typeclass_constellation.json` | 19.07 KB | `640×360` (16:9) | `0–240` (4.00s) | 10 | `31/31/24/18/9/18/4/4` (4 dash) | `1.3–4.2` | `16, 18` | **Cluster A** (11 色) | Manifest + `ReductionLabView` + 校验必需 · 冻结活跃 |
| `lazy_thunk_sharing.json` | 16.08 KB | `640×360` (16:9) | `0–240` (4.00s) | 7 | `21/21/19/8/12/4/3/5` (2 dash, 1 动效) | `1.4–4.2` | `18, 31, 33, 34` | **Cluster A** (10 色) | Manifest + `ReductionLabView` (`lazy-*`/`whnf-*`/`infinite-*`) · 冻结活跃 |
| `chapter_complete_seal.json` | 10.43 KB | `240×240` (1:1) | `0–90` (1.50s) | 5 | `12/12/11/1/9/3/11/0` (1 dash) | `1.5, 2.6, 4.5, 7.5` | — | **Cluster A** (5 色) | Manifest 已注册，当前 0 直接 Swift 调用（P1 可零改直接接线） · 冻结 |
| `lambda_masthead_pulse.json` | 9.06 KB | `200×200` (1:1) | `0–180` (3.00s) | 6 | `12/12/9/5/4/8/4/0` (1 dash) | `1.25–2.2, 8.0–9.0` | — | **Cluster A** (8 色) | `LottiePlayerView` 锁死静态帧 `0.36`（禁止旋转页眉） · 冻结受保护 |
| `chapter_loading_lambda.json` | 17.99 KB | `120×120` (1:1) | `0–84` (1.40s) | 7 | `7/7/3/4/3/4/3/0` | `1.4, 5.0, 5.5` | — | **Cluster B** (3 色) | `EditorialLottieLoadingView` · **v2 官方加载母版**（冻结） |
| `redex_tap_spark.json` | 9.05 KB | `120×120` (1:1) | `0–22` (0.37s) | 4 | `9/9/8/1/7/2/7/0` (`st.w` 动效) | `0.8–1.1, 2.2–2.6` | — | **Cluster B** (2 色) | `ReductionStepperView` β-归约微火花 · **v2 官方微动效母版**（冻结） |
| `sidebar_select_pulse.json` | 4.61 KB | `64×64` (1:1) | `0–17` (0.28s) | 2 | `5/5/5/0/4/0/4/1` (`st.w` 动效) | `0.9, 2.0, 2.8` | `10` | **Cluster B** (1 色) | 已退役（Wave 29 由纯 GPU `StudioSidebarSelectPulse` 取代） · 冻结 |

### 2.2 两大历史色板簇划分与演进边界

1. **Cluster A — Editorial Monograph / Botanical Pine（7 个早期资产，冻结不动）**
   - 涵盖 5 张 16:9 教学图板、`chapter_complete_seal` 与 `lambda_masthead_pulse`。
   - 使用早期松针绿/陶土纸面色板：Botanical Pine `#1E5A50 -> #4CCBA4`（64 次）、Sage `#266A4A -> #4CCBA4`（26 次）、Terracotta `#A85328 -> #F5836B`（34 次）、Charcoal `#1A1B1E -> #F2F3F5`（33 次）、Graphite `#4E535E -> #B2B8C6`（25 次）、Editorial Hairline `#D8D3C8 -> #2E3442`（26 次）、Cotton Folio `#FCFBF8 -> #161921`（24 次）、Pressed Linen `#EDE8DD -> #222733`（6 次），以及 3 组浅底色洗（`#E4EFEA` / `#E4F1EA` / `#F7EAE3`）。
   - **治理规则**：这 7 个资产保持原样、永不破坏其 `LottieThemeAdapter` 映射；**任何新创建的 `v2-governed` 资产严禁再使用 Cluster A 的旧松针绿/旧纸面 Hex**。
2. **Cluster B — Studio Signature Indigo（3 个现代控件资产，v2 官方母版）**
   - 涵盖 `chapter_loading_lambda`、`redex_tap_spark`、`sidebar_select_pulse`。
   - 锚定现代 Studio 色系：`#2B4ACB -> #7C9BFF`（Studio Indigo，14 次）、`#16171B -> #ECEDF0`（Studio Ink）、`#575B66 -> #98A0B0`（Secondary Ink）及已预埋的 `#D6D4CE -> #2B303D`（Studio Hairline）。
   - **治理规则**：所有未来 `v2-governed` 组件以 Cluster B 的笔触密度、留白比例与 Studio Indigo 主色体系为视觉母版，并全面采用 §3 的 10 通道 `@tok:<channel>` 标准色板。

### 2.3 既有几何与描边基线参考
- **概念图板结构**：`640×360`（16:9），外框内缩 `616×336`（圆角 `r=18`，`1.5pt` 细边线），按 3 个教学节拍（`0.0 / 0.34 / 0.67`）结合 `h:1` 停顿帧编排。
- **图标与微动效结构**：正方形 1:1 透明底（不绘制背景矩形框），描边随动收尖（如 `2.8 -> 0.9pt` / `2.6 -> 0.8pt`）。
- **描边层级与虚线规范**：细辅助线 `1.3–1.6pt`、主矢量 `2.0–2.8pt`（众数 `2.2pt`）、高亮脉冲 `3.0–4.2pt`、大号书法笔画 `4.5–9.0pt`；虚线模式取 `[4,4]`、`[5,4]`、`[5,5]`、`[6,5]`、`[5,7]` 或行进动画 `[7,5]`（`o: 0 -> 48`）。

---

## 3. 色彩体系与主题自适应规范（柔白 / 墨夜 / 高对比）

### 3.1 10 个规范语义通道（`@tok:<channel>`）
所有新增 `v2-governed` Lottie JSON 一律以 **Light（`柔白`）标准态 Hex** 制作，并在每个 `fl`（填充）与 `st`（描边）节点的 `nm` 字段显式声明 `@tok:<channel>`（例如 `"nm": "Lambda Stroke @tok:accentCobalt"`）。运行时根据 `柔白`、`柔白 HC`、`墨夜`、`墨夜 HC` 4 态自动映射，**彻底杜绝同一动画复制多份暗黑 JSON**。

| 语义通道（`@tok:*`） | `EditorialPalette` 源 Token | Light (`柔白`) | Light HC | Dark (`墨夜`) | Dark HC | JSON 制作值 Lottie RGB `[0..1]` | 语义职责 |
|---|---|---|---|---|---|---|---|
| `primaryInk` | `ink` | `#16171B` | `#16171B` | `#ECEDF0` | `#ECEDF0` | `[0.086, 0.090, 0.106, 1]` | 核心字形、`λ` 主笔画、主体轮廓 |
| `secondaryInk` | `secondaryInk` | `#575B66` | `#2D303A` | `#98A0B0` | `#D2D8E3` | `[0.341, 0.357, 0.400, 1]` | 辅助连线、坐标轴、类型箭头、次级标注 |
| `accentCobalt` | `accent` *(Studio Indigo)* | `#2B4ACB` | `#1E38AD` | `#7C9BFF` | `#A4BCFF` | `[0.169, 0.290, 0.796, 1]` | 唯一品牌主强调、交互焦点、活跃追踪线 |
| `accentWash` | `tintedSelectionFill` | `#E9EEFC` | `#E0E7FA` | `#1D2742` | `#253359` | `[0.914, 0.933, 0.988, 1]` | 柔和主色节点底衬、选中胶囊内腔 |
| `vermilionSignal` | `vermilion` (`warn`/`fault`) | `#BE443D` | `#9B302A` | `#E37079` | `#F59CA3` | `[0.745, 0.267, 0.239, 1]` | 活跃 Redex、类型空洞、反模式陷阱、Thunk 泄漏 |
| `jadeVerified` | `jade` (`verified`) | `#1B7A5E` | `#115E47` | `#3DC295` | `#69DCB4` | `[0.106, 0.478, 0.369, 1]` | 验证通过、到达范式 NF、严格 O(1) 结论 |
| `amberWarm` | `archivalHighlightRail` / `syntaxLiteral` | `#8F6B3E` | `#5F4226` | `#CFAF82` | `#E3C79E` | `[0.561, 0.420, 0.243, 1]` | 典藏书签、字面量强调、温和提示轨 |
| `hairlineMuted` | `hairline` *(实体等效色)* | `#D6D4CE` | `#B8B7B2` | `#2B303D` | `#4E535D` | `[0.839, 0.831, 0.808, 1]` | 辅助轨道、外框细线、坐标网格、分隔线 |
| `surfaceWell` | `codeWell` / `linen` | `#F2F1EC` | `#ECEBE6` | `#11151E` | `#1D2332` | `[0.949, 0.945, 0.925, 1]` | 容器凹槽、图板胶囊底、代码块底色 |
| `surfaceFolio` | `folio` | `#FFFFFF` | `#FFFFFF` | `#171C28` | `#171C28` | `[1.000, 1.000, 1.000, 1]` | 浮起卡片与概念图板主底面 |

> **精度容差**：JSON 内浮点数按 3 位小数序列化时，门禁允许每通道欧氏误差 **`ΔRGB ≤ 0.008`（约 `≤ 2/255`）**；若颜色存在关键帧动画（`a:1`），每个关键帧的 `s` / `e` 均须落入上述 10 个通道容差内。

### 3.2 明确禁用的色彩红线
- **严禁 `violet` / 霓虹紫 / 品红 / 高饱和青**：`EditorialPalette` 出于 2+1 纪律刻意移除了 `violet` Token；任何带有紫色/荧光渐变/赛博霓虹倾向的 Lottie 均属严重风格漂移，门禁直接拒绝。
- **严禁纯黑 `#000000`**：在宣纸柔白基底上纯黑会导致生硬割裂感，主墨必须严格使用 `primaryInk`（`#16171B`）。
- **严禁将纸面背景 `canvas`（`#FAF9F6` / `#0B0D12`）硬编码进小尺寸图标**：Tier 1–3 素材一律透明底，仅 Tier 4 概念图板允许使用 `surfaceFolio` / `surfaceWell`。

### 3.3 `LottieThemeAdapter` 兼容性与引擎演进路径

**现状审计（`HaskellLearning/LottieEngine/LottieEvaluator.swift`）**：
1. 现有 `LottieThemeAdapter.mappings` 含 **15 对** 量化 `UInt32` O(1) 无锁查找表（11 对 Cluster A + 4 对 Cluster B），并带近邻匹配（`distSq < 0.012`）与亮度反转兜底缓存（上限 512 项，满额淘汰 25%）。
2. **已识别 3 项缺口**（后续引擎迭代需补齐）：
   - **现代 Token 缺口**：`#BE443D`（vermilion）、`#1B7A5E`（jade）、`#8F6B3E`（amber）、`#616672`（mutedInk）、`#F2F1EC`（codeWell）、`#ECEBE6`（linen）、`#E9EEFC`（tintedSelectionFill）尚未录入 15 对表，导致 `#BE443D` 在墨夜下回退为启发式 `#EE554C`（而非精确 `#E37079`），`#1B7A5E` 误吸附到旧 Pine 暗色 `#4CCBA4`（而非精确 `#3DC295`）。
   - **高对比缺口**：`adaptRGBA(_:isDarkTheme:)` 尚未接收 `isHighContrast: Bool`。
   - **Adaptive Palette 隐患**：`EditorialPalette.adaptive` 内部 `theme` 为 `.light`，`LottieAnimationView` 应结合 `@Environment(\.colorScheme)` 解析有效暗黑态：`isDarkThemeOverride ?? (palette.isAdaptive ? (colorScheme == .dark) : palette.isDark)`。

**零破坏双层演进路径（不触碰 10 个既有冻结 JSON）**：
1. **解码期预解析 `@tok:`**：在 `LottieFillStyle` / `LottieStrokeStyle` 解码 `nm` 时一次性解析 `semanticRole: StudioLottieTokenRole?`（运行期零字符串匹配）。
2. **4 态 `StudioLottieTokenPalette` O(1) 直查**：以 `EditorialTheme.swift` 为唯一源码真源构建 `.light` / `.lightHighContrast` / `.dark` / `.darkHighContrast` 4 组预计算 RGBA 静态表；若图层存在 `semanticRole` 且非动态变色，直接 O(1) 读取目标通道（并支持调用点可选 `tokenOverrides`）。
3. **100% 保留 15 对既有 LUT + 增量补齐现代 Token**：完整保留 Cluster A 全部 11 对与 Cluster B 全部 4 对映射以确保 10 个冻结文件像素级一致，同时补充缺失的现代 `EditorialPalette` 光暗/高对比映射对作为非标签资产的精确兜底。

---

## 4. 4 级组件分类与量化预算矩阵（Tier 1–4）

所有新增 `v2-governed` Lottie 必须先归入以下 4 个层级之一，并在 `scripts/lottie_registry.json` 中显式声明 `tier`。各项数值均为 **CI 硬性红线**（Gate 3 / Gate 4 / Gate 6 强制校验）：

| 治理维度 | Tier 1: `micro_icon` | Tier 2: `loading_mark` | Tier 3: `state_emblem` | Tier 4: `concept_plate` |
|---|---|---|---|---|
| **典型场景** | 归约火花、验证勾选、范式印章、HUD 微标 | 书法 `λ` 加载标、行内微加载、离线 WAV 渲染态 | 空状态插画、Hoogle 零命中、启动笔触、画板水印 | 归约实验室 16:9 原理交互图板（严禁进 Reader） |
| **逻辑展示尺寸（SwiftUI pt）** | `20–36pt`（1:1，含 `16–20pt` 行内微标） | `32–56pt`（全屏模态最高 `92pt`） | `48–88pt`（1:1 或 4:3 容器内适配） | `280–480pt` 宽（16:9） |
| **规范制作画布（`w × h` px）** | `64×64` 或 `120×120` | `120×120` | `200×200` 或 `240×240` | `640×360` |
| **制作 `fr` / 运行 `targetFPS`** | `60` / `60` | `60` / `60` | `60` / `60` | `60` / `30`（默认） |
| **时长区间（秒）** | `0.22s – 0.45s` | `1.10s – 1.80s` | `0.80s – 1.80s` | `3.00s – 5.50s` |
| **最大图层数（`ty=4`）** | `≤ 5` | `≤ 8` | `≤ 10` | `≤ 24` |
| **最大总 Shape 操作数** | `≤ 24` | `≤ 40` | `≤ 64` | `≤ 220` |
| **最大压缩体积（KB）** | `≤ 10 KB` | `≤ 20 KB` | `≤ 24 KB` | `≤ 40 KB` |
| **描边宽度比例 `w / min(W,H)`** | `2.0% – 6.5%` (`1.5–7.5px`) | `1.0% – 5.5%` (`1.2–6.5px`) | `0.6% – 4.8%` (`1.2–10px`) | `0.35% – 1.4%` (`1.2–5.0px`) |
| **圆角比例 `r / min(rw,rh)`** | `0.15–0.35` 或 `0.5`（胶囊） | `0.15–0.35` 或 `0.5` | `0.15–0.35` 或 `0.5` | `0.10–0.35` 或 `0.5`（对齐 `StudioRadius`） |
| **最大语义色数（2+1 纪律）** | `≤ 2`（中性 + 1 强调/信号） | `≤ 3` | `≤ 3` | `≤ 6`（严格取自 10 通道表） |
| **循环模式铁律** | **严禁循环**，仅允许 `playOnce`（播完自动归零 CPU） | 仅异步等待 `> 140ms` 期间 `loop`，完成即卸载 | **严禁无限循环**，仅允许 `playOnce` 定格于终点 | 允许 `loop` / `playOnce` / `pingPong`（默认暂停 `isPlaying: false`，典型为 `.loop` 供手动播放/拖拽） |
| **`staticProgress` 与 `reduceMotion`** | `1.0`（完整定格态或静默跳过） | `~0.52`（静态书法代表帧，零 `TimelineView`） | `1.0`（静态完整徽章） | `0.50 – 0.68`（教学高潮帧，允许手动拖拽） |

> **矢量画布与展示尺寸解耦说明**：本引擎以纯矢量等比缩放（`min(w/animW, h/animH)`）居中绘制。因此即便某 UI 槽位展示为 `18pt`、`28pt`、`48pt` 或 `72pt`，其 JSON 制作画布仍须严格选用表内标准画布（如 `64×64` / `120×120` / `200×200` / `240×240`），仅通过 SwiftUI `.frame(width:height:)` 控制最终逻辑像素尺寸，既确保高分屏锐利度，又保证描边比例校验可跨资产一致执行。
> **圆角对齐 `StudioRadius`**：`xs=6`、`sm=10`、`md=14`、`lg=18`、`pill=999`；Tier 4 概念图板标准外框为 `616×336`、`r=18`（对应 `StudioRadius.lg`）。

---

## 5. 动效物理与贝塞尔曲线目录（Motion Physics & Easing）

本规范以 `scripts/lottie_registry.json`（Gate 5 自动化校验）为唯一执行基准，收敛出 **5 条 `v2-governed` 规范三次贝塞尔曲线**（Bodymovin 语法：`o: {x: x1, y: y1}`, `i: {x: x2, y: y2}`），与 `EditorialMotion` 弹簧语义 1:1 对齐：

### 5.1 五条规范缓动曲线（Gate 5 强制预设）

| 规范预设键（`lottie_registry.json`） | 控制点 `(x1, y1, x2, y2)` | 对应 `EditorialMotion` | 适用动效场景 |
|---|---|---|---|
| **`editorial_ease_out`** | `(0.16, 1.00, 0.30, 1.00)` | `snappy` / `heroMorph` | 默认主曲线：书法笔画绘制、节点入场落位与骤减速收束（如 `redex_tap_spark`） |
| **`editorial_ease_in_out`** | `(0.42, 0.00, 0.58, 1.00)` | `disclosure` | 平稳呼吸：加载标笔顺循环、轨道微移与对称往返 |
| **`tactile_snap`** | `(0.22, 1.00, 0.36, 1.00)` | `tactilePress` | 干脆触感：微图标瞬发爆发与快速 `tm` 笔画扫掠 |
| **`spring_settle`** | `(0.22, 0.00, 0.18, 1.22)` | `hudPop` *(受控过冲 `≤ 1.25`)* | **仅限**印章落印（`seal`）与验证勾选（`check`）末端轻弹定格 |
| **`linear`** | `(0.33, 0.33, 0.67, 0.67)` | `constant-velocity` | **严格限定**：连续 `tm` 轨道流转、等速虚线行进或恒速微粒脉冲（严禁用于旋转加载环或普通位移） |

> **`legacy-frozen` 历史实测基线说明（仅供审计溯源，Gate 5 不再接受用于 `v2-governed` 新资产）**：
> 对 10 个既有冻结资产的逆向统计曾测得 `Editorial Ease (0.42, 0.00, 0.20, 1.00)`（153 帧）、`Crisp Reveal (0.25, 0.00, 0.15, 1.00)`（28 帧）与 `Calm Breathing (0.45, 0.00, 0.55, 1.00)`（28 帧）。这 3 条曲线在 v2 治理中被统一收敛为上方 5 条规范预设（其中 `0.45,0,0.55,1` 收敛至 `editorial_ease_in_out`；快出类收敛至 `editorial_ease_out` / `tactile_snap`）。**所有 `v2-governed` 新资产必须严格使用上表 5 条 Gate 5 预设（容差 `±0.02`），否则会被 `verify_lottie_style.py` 拦截。**

### 5.2 合法参数包络与明确禁用区
- **控制点合法包络（Gate 5 校验）**：`x1, x2 ∈ [0.0, 1.0]`，`y1 ∈ [-0.10, 1.05]`，`y2 ∈ [0.0, 1.28]`；与规范预设比对容差为 `±0.02`。
- **关键帧时序约束**：关键帧时间 `t` 必须严格单调递增且位于 `[ip, op]` 区间内。
- **明确禁用动效**：
  1. **严禁弹性果冻 / 橡皮筋多峰回弹**：禁止 `y2 > 1.28` 或 `y1 < -0.10` 的夸张过冲，避免廉价卡通质感破坏专著沉静气息。
  2. **严禁线性机械旋转**：禁止类似系统菊花圈的匀速 360° 旋转圆环（加载状态必须采用 `λ` 书法描边或律动波形）。
  3. **严禁 0 帧跳变**：非 `h:1`（hold）关键帧严禁出现相邻相同时间戳 `t` 或 `0` 帧硬切（需要阶段停顿必须显式使用 `h:1`）。
  4. **严禁高频闪烁**：不透明度或描边严禁以 `> 3Hz` 周期反复闪烁。

---

## 6. 纯 Swift 渲染引擎能力契约（`HaskellLearning/LottieEngine/`）

仓库内置零第三方依赖的纯 SwiftUI `Canvas` Lottie 渲染引擎（`LottieEngineBackend.isThirdPartyLottieLinked == false`），由 `LottieModel.swift`（解码）、`LottieEvaluator.swift`（求值与主题重映射）与 `LottiePlayerView.swift`（生命周期与帧率调度）组成。任何超出引擎能力的 JSON 特性都会被静默忽略或造成视觉破损，**Gate 1 会在 CI 阶段直接拦截**。

### 6.1 Lottie v5.x 支持与禁用特性矩阵

| 类别 | **SUPPORTED（引擎原生支持）** | **UNSUPPORTED / FORBIDDEN（严禁出现在 JSON 中）** |
|---|---|---|
| **图层类型（`ty`）** | 仅 **`ty:4`（Shape Layer）** 参与渲染（解码期预反转 painter's order）。`ty:3`（Null）仅允许在被子图层 `parent` 引用且无形状时作为变换父节点。 | `ty:0` Precomp、`ty:1` Solid、`ty:2` Image、`ty:5` Text、`ty:6` Audio、`ty:13` Camera；忽略图层 `st`/`sr`；严禁 `bm != 0`、`ao != 0`、`ddd != 0`。 |
| **形状节点（`ty`）** | `gr`（嵌套组）、`rc`（`.continuous` 圆角矩形）、`el`（椭圆，支持 `d:3` 顺/逆时针 4 段贝塞尔）、`sh`（三次贝塞尔 `v`/`i`/`o`/`c`，支持同顶点数形变）、`fl`（填充，支持 `r:2` even-odd）、`st`（描边，`lc`/`lj`/`ml` 及 `d` 虚线含动态偏移 `o`）、`tm`（Trim Paths `s`/`e`/`o`，自动向子组继承）、`tr`（`p`/`a`/`s`/`r`/`rz`/`o`/`sk`/`sa`）。 | `gf`（渐变填充）、`gs`（渐变描边）、`sr`（多边形/星形）、`rp`（Repeater）、`mm`（Merge Paths）、`rd`（Round Corners）、`pb`（Pucker/Bloat）、`tw`（Twist）、`zz`（Zig-Zag）、`op`（Offset Path）——解码为 `.unknown` 跳过；严禁 `tm.m == 2`（individually 模式未实现）。 |
| **关键帧与求值** | 静态 `a:0`、关键帧 `a:1`（标量、向量、分离 X/Y `s:true`、颜色 0–1/0–255、路径）、三次贝塞尔 `o`/`i`（8 步 Newton-Raphson + 18 步二分兜底）、停顿帧 `h:1`、旧式 `s`+`e` 与新式 `s` 链式关键帧。 | 空间曲线切线 `to`/`ti`（引擎忽略）、向量分通道独立缓动（仅取 `x[0]`/`y[0]`）、表达式 `"x"`、遮罩 `masksProperties`、轨道蒙版 `tt`/`td`、图层特效 `ef`、非空顶层 `assets`/`refId`、`markers`、3D 变换 `rx`/`ry`/Z。 |

### 6.2 性能生命周期与内存契约
1. **零闲置 CPU 时钟隔离**：`LottieAnimationView` 仅在 `effectivePlaying == true` 时挂载 `TimelineView(.animation(minimumInterval: 1 / targetFPS))`；当处于暂停态、`isVisible == false`（`.onDisappear`）、`isOwningModeActive == false`（跨 Tab）、`scenePhase != .active`（退后台）、`accessibilityReduceMotion == true`、`isStaticBrandAsset`（`lambda_masthead_pulse`）或 `.playOnce` 到达 `1.0` 时，**完全卸载 `TimelineView`**，回退为单帧同步 `Canvas(rendersAsynchronously: false)`，实现 **`0.0%` 闲置 CPU/GPU 唤醒**。
2. **跨工作区自动挂起与恢复**：播放态挂载 `WorkspaceActiveModeGuard`（切出当前 Tab 立即保存 `anchorProgress` 并冻结时钟）与 `LottieWorkspaceResumeGuard`（切回时恢复播放）。
3. **单次播完即卸载范式**：Tier 1 微动效（如 `redex_tap_spark`）采用 `.playOnce` 搭配外层状态计时器，在动画结束后立即从视图树移除（如 22 帧 = 367ms，390ms 后自动 unmount）。
4. **状态同步节流与无绑定快路径**：循环播放且未传 `$progress` 时（如 `EditorialLottieLoadingView`）走零 `.onChange` 快速路径；传入 `$progress` 绑定时，按 `Δ >= 0.025` 节流回写，避免每帧触发父视图 SwiftUI Diff。
5. **代表静态帧注册**：每个新增素材必须在 `LottieAnimationView.representativeStaticProgress(for:loopMode:)`（以及未来 `StudioLottiePreset`）中登记精确的静态进度点，确保 `reduceMotion` 与默认暂停态呈现信息量最清晰的一帧。
6. **异步解码与零 `.pbxproj` 改动**：`LottieCache.shared` 为线程安全单例（`NSLock` + `Task.detached(.userInitiated)`），依次检索 `Lottie/`、`Resources/Lottie/`、Bundle 根目录；由于 `HaskellLearning/Resources/Lottie` 在 `scripts/generate_xcodeproj.py` 中配置为蓝色文件夹引用（`lastKnownFileType = folder`），新增 `.json` 资产**无需修改 `project.pbxproj`**。

---

## 7. 全系统组件 Lottie 自定化 3 级路线图（Tier A / Tier B / Tier C）

全系统 5 大工作区（精读 Reader、归约实验室 Reduction、Typeclass 图谱、Hackage 探索、模式速查与 5 大交互工坊）及 WidgetKit 按如下 3 级边界划分：

### Tier A — 既有冻结清单（严禁重设计）

#### A1. 既有 5 个核心引擎与 Swift 封装组件（冻结接口与视觉行为）
| 组件名 | 源码位置 | 职责与性能契约 |
|---|---|---|
| `LottieAnimationView` | `HaskellLearning/LottieEngine/LottiePlayerView.swift:21` | 纯 Swift `Canvas` 核心播放器；暂停零 `TimelineView`、离页/退后台/减弱动态自动冻结、30fps 默认 / 60fps 可选 |
| `EditorialLottieLoadingView` | `HaskellLearning/LottieEngine/LottiePlayerView.swift:355` | 60fps 品牌书法 `λ` 加载视图（`chapter_loading_lambda.json`，零旋转环），已接入 Reader（`>140ms`）、Reduction、Typeclass |
| `LottieCache` / `LottieEvaluator` / `LottieThemeAdapter` | `HaskellLearning/LottieEngine/LottieEvaluator.swift:9,83,241` | 异步解码缓存 + 路径求值器 + O(1) 无锁光暗色板映射器（15 对基线表） |
| `ReductionLottieCanvasStageView` | `HaskellLearning/Features/Reduction/ReductionLabView.swift:2295` | 归约实验室抽屉内 16:9 默认暂停概念演示台，支持播放/暂停、进度拖拽、`0.5×/0.65×/1×` 变速与节拍跳转 |
| `AdaptiveConceptLottieLeaf` | `HaskellLearning/Theme/EditorialComponents.swift:10989,11697` | `EditorialConceptMediaCard` 内部自适应暗黑态隔离叶节点（注意：`ChapterReaderView:3727` 过滤 `.isVideo`，保证精读区纯视频） |

#### A2. 既有 10 个捆绑 JSON 资产（SHA-256 锁定，见 §2.1 全景表）
- 活跃 7 个：`chapter_loading_lambda.json`、`redex_tap_spark.json`、`fold_reduction_flow.json`、`functor_applicative_monad.json`、`lazy_thunk_sharing.json`、`zipper_tree_focus.json`、`typeclass_constellation.json`。
- 冻结未接线 1 个：`chapter_complete_seal.json`（不重设计，归入下方 Tier B P1 纯代码接线）。
- 冻结受保护/已退役 2 个：`lambda_masthead_pulse.json`（锁死静态）、`sidebar_select_pulse.json`（侧栏已迁纯 GPU，不回退）。

---

### Tier B — 高价值自定义 Lottie 候选清单（P0 / P1 / P2 官方需求池）

> 以下 11 项为全系统经过严格筛选的增量 Lottie 需求池。**除第 8 项复用既有冻结印章外，其余 10 项均须按 `v2-governed` 标准制作**（使用 §3 规范 `@tok:` 通道与 §4 标准制作画布），并保证 `0.0%` 闲置 CPU 与 `reduceMotion` 静态帧。

| 优先级 | 候选资产名与目标接入位点（`File:Line`） | 所属 Tier | 制作画布 / 展示 pt | 时长 & FPS | 触发时机 | 循环模式 | 规范 `@tok:` 语义色 | 预期体验与工艺价值 |
|---|---|---|---|---|---|---|---|---|
| **P0** | **`empty_state_editorial_glyph`**（含空搜索/空书签/空稿纸变体）→ `StudioSidebarEmptyState`（`EditorialComponents:8532` 全 5 侧栏）+ 新建 `StudioDetailEmptyState` 替换 `HackageEmptyDetailView`（`HackageExplorerView:2775`）、`TypeclassGraphView:1950,3297,4470`、`PatternsCheatsheetView:823` 的裸 `ContentUnavailableView` | `state_emblem` | `200×200` px（侧栏 `48pt` / 详情 `72pt`） | `0.85s` @ 60fps | 空状态挂载或空原因切换 | `.playOnce`（定格 `1.0`） | `@tok:secondaryInk` + `@tok:accentCobalt` + `@tok:hairlineMuted` | 一举统一 5 大工作区 15+ 处风格割裂的空状态，建立瑞士-日式制图墨迹品牌识别。 |
| **P0** | **`verification_check_flourish`** → `MonographQuizBlockView`（`ChapterReaderView:11367` `isSolved`）、`MonographExercisePracticeLeaf`（`:11688`「验证通过」）、`TypedHolesWorkbenchView`（`TypeclassGraphView:3640`「类型匹配」& `:4009` 最终合一类型） | `micro_icon` | `120×120` px（行内 `28–36pt`） | `0.42s` @ 60fps | 答对测验、填完练习或 Typed Hole 合一成功（配 `StudioHaptics.success()`） | `.playOnce`（520ms 后冻结/卸载） | `@tok:jadeVerified` 书法对勾 + `@tok:accentCobalt` 4 向微刻度 | 将三大核心教学验证时刻从平淡 SF Symbol 升级为克制的活版印墨仪式感（零彩带/XP）。 |
| **P0** | **`inline_lambda_pulse`**（+ 全屏加载复用冻结 `EditorialLottieLoadingView`）→ **复用冻结** `EditorialLottieLoadingView` 接入 `HackageLoadingDetailView`（`HackageExplorerView:2757`）、`PatternsDetailView`（`PatternsCheatsheetView:767`）、`TypeclassGraphView:1950`；**新增微加载** `inline_lambda_pulse` 接入 `ChapterSidebarView:966`、`HackageSidebarLoadingRow:1995` | `loading_mark` | `120×120` px（行内 `16–20pt` / 列表行 `24pt`） | `1.15s` @ 60fps | 异步数据集/索引加载中（`!isCoreLoaded` / `!isIndexLoaded`） | 仅加载中 `.loop`，就绪即卸载 | `@tok:accentCobalt` 主轨 + `@tok:hairlineMuted` 底轨 | 彻底清除全应用残留的原生 `ProgressView()` 旋转环，全 5 模块统一 Haskell 书法加载语言。 |
| **P1** | **`normal_form_seal_flourish`** → `ReductionPredictCompletionBanner`（`ReductionStepperView:4915`「已推演至最终范式」）& 范式到达徽章（`:4505`「范式 NF」） | `micro_icon` | `120×120` px（`32–36pt` 前置徽章） | `0.45s` @ 60fps | 单步、点击 Redex 或预测题抵达 `step.isFinalStep == true` | `.playOnce`（定格 Jade `⊢ NF` 印章） | `@tok:jadeVerified` 外印 + `@tok:primaryInk` 几何内核 | 与 `redex_tap_spark.json` 形成叙事闭环：炽热归约火花最终收敛为沉静的翡翠范式落印（若未来升格 `state_emblem` 须改用 `200×200` px & `0.85s`）。 |
| **P1** | **`splash_lambda_draw`** → `EditorialLoadingSplashView`（`RootShellView:1930`，替换当前静态 `EditorialStaticBrandMark(size: 68)`） | `state_emblem` | `200×200` px（`68–76pt`） | `0.90s` @ 60fps | 冷启动且 `!repository.isCoreLoaded` | `.playOnce`（单次落笔静止，绝不旋转） | `@tok:accentCobalt` 笔锋 + `@tok:surfaceWell` 纸砖底衬 | 呈现 Apple Design Award 级别的首帧「落墨成章」入场，同时严守不旋转页眉铁律。 |
| **P1** | **双资产拆分：`strudel_wav_export_wave` + `strudel_wav_export_done`** → `StrudelSongStudioView` `wavExportButton`（`InteractivePlaygroundsView:6561,7378`，替换 `ProgressView().controlSize(.mini)`） | `loading_mark`（渲染） / `micro_icon`（完成） | 均为 `120×120` px（按钮 `18pt` / 完成态 `28pt`） | `1.15s`（渲染） / `0.40s`（完成） @ 60fps | 点击「导出 WAV」及 `StrudelOfflineWAVRenderer.render4BarWAV` 完结 | `wave` 渲染期 `.loop`；`done` `.playOnce` 播完即卸载 | `@tok:accentCobalt` 三柱谐波 / `@tok:jadeVerified` 完成收束 | 按注册表「单文件单 Tier 单循环模式」拆分为 2 个独立 JSON，以原生谐波律动替代通用小菊花。 |
| **P1** | **`hoogle_zero_hit_signature`** → `HackageIndexSignaturesScopeList`（`HackageExplorerView:1867`）& `HackageCuratedScopeList`（`:1743`）当查询含类型语法（`->`, `=>`, `::`）且 0 命中 | `state_emblem` | `200×200` px（展示区 `56–64pt`） | `0.85s` @ 60fps | Hoogle 类型签名检索结果为空 | `.playOnce`（定格 `a -> ? -> b` 断矢图） | `@tok:secondaryInk` 类型箭 + `@tok:vermilionSignal` 空洞节点 | 将 Hackage 死胡同式的 0 命中界面转化为直观、Haskell 原生的类型合一视觉提示。 |
| **P1** | **纯代码接线既有冻结 `chapter_complete_seal.json`（零素材改动）** → `MonographChapterFooterView`（`ChapterReaderView:12339` `willBeCompleted == true`） | `state_emblem` *(legacy-frozen)* | 既有 `240×240` px（展示 `36pt` 瞬态浮层） | 既有 `1.50s` @ 60fps | 用户主动点击「标记本章已精读」（取消勾选或滚动绝不触发） | `.playOnce`（严格挂载 1.55s 后卸载） | 保留既有冻结 Cluster A Pine/Jade 映射 | 零资产重做成本激活已打磨完成的精装章印，且对精读 120fps 滚动零负担。 |
| **P2** | **`monad_transformer_layers_plate` & `stm_tlog_commit_plate`** → 仅限 `ReductionConceptMediaDrawer`（`ReductionLabView:1553`，匹配 `reader-env-threading` / `state-monad-threading` / `either-railway-bind` — **严禁进入 Reader**） | `concept_plate` | `640×360` px（16:9 演示台） | `4.00s`（制作 `60fps` / 运行 `30fps`） | 归约实验室展开「原理动态演示」并点击播放/拖拽 | 默认暂停，用户触发 `.loop` | `@tok:surfaceFolio` + `@tok:accentCobalt` + `@tok:jadeVerified` + `@tok:vermilionSignal`（≤ 6 色） | 补齐归约实验室高阶专题概念图板覆盖，同时严格维持精读区纯 `.mp4` 红线。 |
| **P2** | **`scratchpad_ink_hint`** → `PencilScratchpadView.swift:2180`（替换 `strokeCount == 0` 时的静态 `applepencil.and.scribble`） | `state_emblem` | `200×200` px（展示 `60–72pt`） | `0.85s` @ 60fps | 打开空白草稿本（`strokeCount == 0`） | `.playOnce`（轻绘 `λx → x` 细线后静置，落笔即卸载） | `@tok:secondaryInk`（45% 不透明度） | 以一笔克制的 Apple Pencil 手写 `λ` 细线水印邀请书写，首笔落下零残留卸载。 |
| **P2** | **`hud_toast_semantic_glyph`** → `StudioHudToastView`（`EditorialComponents:11722` 高信号 `.jade` / `.accent` 确认提示） | `micro_icon` | `64×64` px（`20pt` 嵌于 `24pt` 底洗） | `0.38s` @ 60fps | `store.showHud(...)` 收藏、标已读、保存编曲、导出 WAV | `.playOnce`（随 Toast 消失卸载） | `@tok:accentCobalt` / `@tok:jadeVerified` / `@tok:vermilionSignal` | 为低频高价值确认胶囊赋予手工矢量笔触，同时零常驻开销。 |

---

### Tier C — 严禁使用 Lottie / 保持原生 GPU 区（DO NOT CONVERT TO LOTTIE）

以下 **10 类界面与动效场景严禁改用 Lottie**，必须永久保持原生 GPU / Metal / CoreText / AVPlayer / AppIntent 实现：

| # | 禁用 Lottie 区域 | 精确代码定位 | 必须保持原生 GPU / 非 Lottie 的技术与产品理由 |
|---|---|---|---|
| **1** | **120Hz 液态拉伸滑块与模式切换器** | `StudioModeSwitcherCapsule` + `LiquidPillThumb`（`RootShellView:1399,1484`）、`StudioLiquidSegmentedControl`（`EditorialComponents:854,938`）、`StudioLiquidFilterChipBar`（`:1483,1563`）、`StudioFontScaleSlidingThumb`（`:1955`） | 依赖 120Hz 连续手指跟手速度耦合、动态 `AnimatablePair` 挤压形变（`scaleX`/`scaleY`）、橡皮筋越界阻尼与 `< 1ms` 可中断弹簧物理。 |
| **2** | **全 5 侧栏选中导轨、脉冲与筛选落定** | `StudioSidebarSelectionRail`（`EditorialComponents:8593`）、`StudioSidebarSelectPulse`（`:8633`）、`StudioSidebarFilterSettleModifier`（`:8715`）、`StudioSidebarRowButtonStyle`、`StudioTactileButtonStyle`（`EditorialTheme:2017`） | Wave 29 已刻意以纯 GPU `keyframeAnimator` 取代 `sidebar_select_pulse.json`，消除高频虚拟化列表点击时的 `Canvas`/JSON 开销。 |
| **3** | **精读区 120fps 滚动表面、CoreText 叶、页码拖拽与 PencilKit 墨迹** | `ChapterReaderView`（`ReaderScrollCanvasView:7117`、`ReaderFlatBlockRow:7618`、`ReaderProgressHairlineView:7836`、`AppleBooksReadingFolioPill:8202`、`AppleBooksSectionScrubberPopover:8444`、`AppleBooksBookmarkRibbonButton:9299`、`MonographSectionHighlightBarLeaf:9627`）、`PencilScratchpadView:1181,2157` | A10X 零 `@Environment` 120fps 滚动隔离、动态 `UIColor` 零 Diff 切主题、PencilKit 原生 Metal 低延迟墨迹；**产品铁律：精读正文严禁交互式 Lottie 图板**。 |
| **4** | **全部 6 部 Manim 1080p HD 概念解说视频（`.mp4`）** | `fold_reduction.mp4`、`functor_applicative_monad.mp4`、`zipper_navigation.mp4`、`monad_transformer_stack.mp4`、`thunk_space_leak.mp4`、`stm_transaction_retry.mp4`（`EditorialComponents:10615`、`ChapterReaderView:9556`、`ReductionLabView:1673`） | **产品硬性不变式**：36 秒三幕式 Manim 高清数学排版视频由硬件 H.264/HEVC 解码器驱动（按需挂载 `AVPlayer`、离屏卸载），不可降级为 Lottie。 |
| **5** | **Typeclassopedia 3 层预烘焙 GPU 图谱与 Gecko 类型树** | `TypeclassGraphStageView` / `TypeclassCanvasViewport` / `TypeclassGPUGraphViewportView`（`TypeclassGraphView:4906–5050+`）、`TypeclassDraftingTileCache`（`:4979`）、`GeckoTypeSignatureDiagram`（`:8923–9569`） | 3 层预烘焙 `CALayer` + `CAReplicatorLayer` 合成实现 0ms CPU 120Hz 缩放平移、动态祖先后代高亮与任意 Haskell 类型 AST 布局。 |
| **6** | **全 5 大交互工坊实时 GPU 画布** | `InteractivePlaygroundsView.swift`：`CubeComposer`（`:1697,1724`）、`EnsoWireCanvas`（`:2597`）、`StrudelCycleWheelCanvas`（`:3930`）、`SongSequencerNotesCanvas` / `SongPlayheadCanvas` / `SongBarPlayingBeacon`（`:7649,7854,8021`）、`OpticsFocusBeamCanvas`（`:9481`） | 由实时 Haskell 表达式求值图、实时 `AVAudioEngine` / Strudel BPM 相位时钟及 60–120Hz 直接触控几何驱动。 |
| **7** | **归约表达式 AST 变形、步进拖拽条与错答轻抖** | `RedexMetamorphosisModifier`、`ReductionProgressScrubber`（`ReductionStepperView:4978`）、`EditorialShakeEffect`（Quiz / Reduction Predict / Typed Holes） | 与任意宽度 Haskell AST 词元排版强耦合，依赖连续拖拽与瞬时可中断弹簧物理。 |
| **8** | **32-Bit 像素搜索彩蛋与纸纹/Metal 背景层** | `StudioPixelSearchEasterEgg`（`EditorialComponents:2706`）、`StudioCanvasBackdrop`（`:659` 不透明 128×128 `noneSkipLast` RGB 瓦片）、`ArchitecturalShaderSurface`（`:694` Metal `.colorEffect`） | 88 秒 4 幕程序化像素动画支持瞬时定格打断，零透明通道纸纹瓦片贴合 TBDR 带宽最优路径，改 Lottie 会严重劣化 A10X 过绘与内存。 |
| **9** | **WidgetKit 桌面与锁屏小组件** | `HaskellLearningWidget/DailyHaskellCardWidget.swift`（`.systemSmall` / `.systemMedium` / `.systemLarge` / `.accessoryRectangular`、`FlipDailyCardIntent`、`CycleDailyCardIntent`） | **WidgetKit 平台限制**：静态归档时间线严格禁止持续 `TimelineView` / Lottie 动画，必须保持原生 `AppIntent` 快照切换。 |
| **10** | **常规编辑微控件与轻量弹窗** | `EditorialFluidDisclosure`、`StudioDisclosureChip`、`StudioResetButton`、`StudioBookmarkButton`、`StudioCrossLinkPill`、`RootAppearancePopoverOverlay`（`RootShellView:725`） | 纯 GPU `scaleEffect`/`rotationEffect`/`opacity` 与 SF `.symbolEffect(.bounce)` 零解码开销，保持 Wave 29 跨模块触感一致。 |

---

## 8. 防漂移生产工作流、代码接入规范与验收清单

### 8.1 标准开发 5 步法（SOP）

1. **Step 1 — 选题与层级确认**
   - 核对目标场景不在 §7 Tier C 禁区，且非已有冻结资产的重复造轮子。
   - 选定唯一层级（`micro_icon` / `loading_mark` / `state_emblem` / `concept_plate`），锁定画布尺寸、最大图层数、体积、时长、色数与循环模式预算。
2. **Step 2 — 规范矢量资产生成**
   - 使用 Light（`柔白`）标准态 RGB 值制作纯 `ty:4` 矢量 Lottie JSON，每个 `fl` / `st` 节点的 `nm` 必须携带合法 `@tok:<channel>` 标签，全部描边 `lc=2, lj=2, ml=4`，缓动严格取自 §5 的 5 条规范曲线。
   - 导出压缩（minified）UTF-8 JSON 至 `HaskellLearning/Resources/Lottie/<lower_snake_case>.json`（因 `Resources/Lottie` 为蓝色文件夹引用，**严禁**手动修改 `project.pbxproj`；且**严禁**将治理元数据或脚本放入 `HaskellLearning/Resources/` 目录）。
3. **Step 3 — 注册表与清单登记**
   - 在 `scripts/lottie_registry.json` 添加条目，声明 `status: "v2-governed"`、`tier`、`loopMode`、`staticProgress`、`notes` 等必填元数据。
   - 若为 `concept_plate`，同步在 `HaskellLearning/Resources/Data/animations_manifest.json` 注册匹配的 `resourceName` 与 3 幕节拍说明。
4. **Step 4 — 8 道自动化防漂移门禁验收**
   - 运行完整校验链并确认全部 `0 [FAIL]`：
     ```bash
     python3 scripts/verify_lottie_style.py
     python3 scripts/verify_lottie_style.py --self-test
     python3 scripts/verify_swift_project.py
     python3 scripts/verify_curriculum_contracts.py
     ```
   - **`scripts/verify_lottie_style.py` 8 道门禁清单**：
     - **Gate 1（引擎安全 — 全资产）**：合法 JSON、有限数值、仅 `ty:4`（及被引用的 `ty:3`）、Shape 严格限定 `{"gr","rc","el","sh","fl","st","tm","tr"}`、禁用 `assets`/`masksProperties`/`tt`/`td`/`ef`/`bm!=0`/`ddd!=0`/`ao!=0`/`"x"`/`to`/`ti`/`tm.m==2`、贝塞尔 `v/i/o` 长度一致。
     - **Gate 2（既有冻结守护）**：全部 10 个 `legacy-frozen` 文件磁盘存在且 SHA-256 指纹与注册表逐字节一致。
     - **Gate 3（Tier 量化预算 — `v2-governed`）**：画布 `w×h`、`fr==60`、时长、图层数、Shape 总数、KB 体积、`lc=2/lj=2`、描边与圆角比例。
     - **Gate 4（规范色板与 `@tok:` — `v2-governed`）**：每项 `fl`/`st` 携带合法 `@tok:<channel>` 且 RGB 匹配 Light 标准值（`ΔRGB ≤ 0.008`）、满足 2+1 最大色数、拒绝 `#000000` 与违禁色。
     - **Gate 5（动效曲线包络 — `v2-governed`）**：`t` 在 `[ip, op]` 内单调递增、手柄在合法包络内、匹配规范预设（容差 `±0.02`）、拒绝非法 0 帧跳变。
     - **Gate 6（Reduce Motion 非空帧证明 — `v2-governed`）**：校验 Tier 循环规则（`micro_icon`/`state_emblem` 强制 `playOnce`），求值 `ip + staticProgress * (op - ip)` 并断言至少 1 个可见图层不透明度 `> 10%`。
     - **Gate 7（命名、注册表与清单同步 — 全资产）**：强制小写 `snake_case`、零孤儿 JSON、注册表与磁盘双向一致、`concept_plate` 与 `animations_manifest.json` 同步。
     - **Gate 8（`EditorialTheme.swift` SSOT 双向防漂移）**：正则直采 `EditorialTheme.swift` 四态 Hex 字面量，断言与 `scripts/lottie_registry.json` 1:1 完全一致。
5. **Step 5 — Swift 接入与生命周期接线**
   - 在 `LottieAnimationView.representativeStaticProgress(for:loopMode:)`（或后续 `StudioLottiePreset`）注册静态代表帧。
   - 按 Tier 选择 `targetFPS`（Tier 1–3 用 `60.0`，Tier 4 用 `30.0`），高频触发位点在视图初始化前调用 `LottieCache.shared.preload(...)`，单次微动效在播完后显式置空状态卸载视图。

#### Swift 标准接入范式（Tier 1 微反馈单次播完即卸载示例）
```swift
if isShowingVerificationFlourish {
    LottieAnimationView(
        name: "verification_check_flourish",
        loopMode: .playOnce,
        speed: 1.0,
        isPlaying: !reduceMotion,
        isDarkTheme: palette.isDark,
        targetFPS: 60.0
    )
    .frame(width: 32, height: 32)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .task(id: flourishNonce) {
        // 动画时长 0.42s，预留缓冲后自动卸载，确保 0.0% 闲置 CPU
        try? await Task.sleep(for: .milliseconds(520))
        guard !Task.isCancelled else { return }
        isShowingVerificationFlourish = false
    }
}
```

### 8.2 PR / Agent 评审 10 条硬核自检 Checklist（任意 1 条不通过即拒绝合入）

- [ ] **1. 冻结资产零触碰**：未修改任何 10 个 `legacy-frozen` Lottie JSON 文件或 5 个冻结 Swift 组件的既有视觉表现（Gate 2 SHA-256 通过）。
- [ ] **2. 严守 Tier C 禁区与产品红线**：未将液态滑块、侧栏脉冲、Reader 滚动/6 部 `.mp4`、Typeclass 图谱、5 大工坊画布或 WidgetKit 改用 Lottie；零 XP/彩带/反光/靶心。
- [ ] **3. 纯 Swift 引擎子集 100% 合规**：仅含 `ty:4` 与 `gr/rc/el/sh/fl/st/tm/tr`；零渐变 `gf/gs`、零文本/图片/预合成、零遮罩/蒙版/表达式/空间切线（Gate 1 通过）。
- [ ] **4. 严守 Tier 1–4 量化红线**：画布 `w×h`、`fr=60`、时长、图层数、Shape 数、文件 KB、描边比与圆角比均严格在目标 Tier 上限内，且全部描边 `lc=2, lj=2`（Gate 3 通过）。
- [ ] **5. 2+1 色彩纪律与 `@tok:` 完整标注**：全部 `fl`/`st` 均带合法 `@tok:<channel>` 标签，Light RGB 误差 `≤ 0.008`，严禁 `violet`/霓虹紫/纯黑 `#000000`，且不超 Tier 色数上限（Gate 4 & Gate 8 通过）。
- [ ] **6. 规范贝塞尔曲线与零机械动效**：所有关键帧使用 §5.1 与 `scripts/lottie_registry.json` 登记的 5 条 Gate 5 规范预设（`editorial_ease_out` / `editorial_ease_in_out` / `tactile_snap` / `spring_settle` / 受控 `linear`，容差 `±0.02`），无果冻过冲（`i.y ≤ 1.28`）、无匀速旋转加载环、无 0 帧跳变（Gate 5 通过）。
- [ ] **7. `0.0%` 闲置 CPU 证明**：`micro_icon` 与 `state_emblem` 为 `.playOnce` 且播完即卸载/冻结；`loading_mark` 仅在异步加载期间挂载；`concept_plate` 默认 `isPlaying: false`；不干扰 `WorkspaceActiveModeGuard` 与 `.onDisappear` 卸载。
- [ ] **8. 无障碍 `reduceMotion` 非空帧验证**：已在 `scripts/lottie_registry.json` 与 `LottieAnimationView.representativeStaticProgress` 注册有效 `staticProgress`，开启「减弱动态效果」时渲染清晰非空白静态图（Gate 6 通过）。
- [ ] **9. 四态视觉实测通过**：已在 `柔白`、`柔白 HC`、`墨夜`、`墨夜 HC` 四种外观下核验对比度、描边锐度与底色融合度，无暗色模式漂白/发灰/色相偏移。
- [ ] **10. 注册表与全量校验链全绿**：资产已规范命名并登记于 `scripts/lottie_registry.json`（及按需 `animations_manifest.json`），无 `project.pbxproj` 无效改动，且 `verify_lottie_style.py`、`verify_swift_project.py`、`verify_curriculum_contracts.py` 全部 `exit 0`。

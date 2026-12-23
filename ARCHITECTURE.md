# HaskellLearning iPadOS — Architecture Overview

**Targets:** `HaskellLearning` (iPadOS 17.0+, Swift 5.0, 78 Swift files + 1 Metal shader), `HaskellLearningWidgetExtension` (WidgetKit `.appex`, Swift 6.0, 4 top-level Swift files), and `HaskellLearningTests` (hosted Simulator `XCTest` bundle, 8 test suites / 51 tests + shared `DailyCardStore.swift`).
**Project Generation & Guardrails:** Deterministic Xcode 26.6 project generated via `scripts/generate_xcodeproj.py`, audited by `scripts/verify_swift_project.py` and `scripts/verify_curriculum_contracts.py`, and synced with `project.yml`.

---

## 1. One-Way Dependency Layers

All code follows strict one-way dependencies from shell views down to framework-free core engines and value models:

```mermaid
flowchart TD
    App["App Shell (App/)"] --> Features["Feature Modules (Features/*)"]
    App --> Services["Services & Search Engines (Services/)"]
    App --> Theme["Editorial Theme & Primitives (Theme/)"]
    Features --> Theme
    Features --> Services
    Features --> Lottie["Native Lottie Engine (LottieEngine/)"]
    Features --> Core["Core Models & Pure Layout/Math (Models/)"]
    Services --> Core
    Theme --> Core
    Lottie --> Core
    Widget["WidgetKit Extension (HaskellLearningWidget/)"] --> DailyStore["DailyCardStore (Foundation-only)"]
    Tests["Unit Test Moat (HaskellLearningTests/)"] -. "@testable import" .-> App
    Tests -. "direct compile" .-> DailyStore
```

- **Core (`Models/`, `Services/HoogleTypeCanonicalizer.swift`, `Services/PreindexedHackageSearch.swift`, pure feature parsers, `DailyCardStore.swift`)**: Plain value types and deterministic pure algorithms (`Foundation` / `CoreGraphics` only where geometry is required; zero SwiftUI/UIKit view dependencies).
- **Engines & Services (`Services/CurriculumRepository.swift`, `LottieEngine/`, `Theme/`)**: Off-main-thread JSON decoding, pre-indexed UTF-8 Hackage search, theme-invariant adaptive text/syntax caches, GPU/raster bridges, and native Bodymovin v5 vector animation rendering.
- **Features (`Features/{Reader,Typeclass,Reduction,Hackage,Mastery}/`)**: Isolated per-workspace state coordinators, sidebars, canvases, and detail views. High-frequency state (scroll progress, camera pan/zoom, playhead ticks, audio DSP) is isolated from workspace-wide models.
- **App Shell (`App/`)**: Root scene, keep-alive mode switching, URL deep-link router (`haskelllearning://`), and `#if DEBUG` performance benchmark drivers.

---

## 2. Directory & File Map (82 Production Swift Files + 1 Metal Shader)

### `HaskellLearning/App/` (5 files)
| File | Responsibility |
| --- | --- |
| `HaskellLearningApp.swift` | `@main` entry point, window setup, `haskelllearning://` deep-link router |
| `RootShellView.swift` | Regular/Compact adaptive root shell & workspace container |
| `RootKeepAliveCoordinator.swift` | Zero-teardown mode switching & keep-alive mount latches |
| `StudioModeSwitcherCapsule.swift` | Floating editorial mode switcher chrome |
| `DebugPerformanceBenchmarks.swift` | `#if DEBUG` automated perf & stress benchmark drivers |

### `HaskellLearning/Models/` (3 files)
| File | Responsibility |
| --- | --- |
| `CurriculumModels.swift` | `Foundation`-only `Codable`/`Sendable` domain models for all 9 offline JSON datasets |
| `TypeclassLayoutEngine.swift` | Pure Sugiyama DAG layout (`TypeclassLayoutEngine`) + `PreparedTypedHole*` builders |
| `AppStateStore.swift` | Persisted learning progress, bookmarks, theme, font scale, and navigation state |

### `HaskellLearning/Services/` (3 files)
| File | Responsibility |
| --- | --- |
| `CurriculumRepository.swift` | Two-phase parallel cold-launch JSON loading, O(1) lookup indices, `lookupSymbolForTap` |
| `HoogleTypeCanonicalizer.swift` | Pure Haskell type tokenizer, α-equivalence skeleton, and argument-order fingerprint |
| `PreindexedHackageSearch.swift` | Zero-allocation UTF-8 pre-indexed search across 62 curated, 13,336 index, and 1,500 package entries |

### `HaskellLearning/LottieEngine/` (3 files — filenames audited by `verify_swift_project.py`)
| File | Responsibility |
| --- | --- |
| `LottieModel.swift` | Pure `Codable`/`Sendable` Bodymovin v5 vector schema & pre-indexed layer maps |
| `LottieEvaluator.swift` | Cubic-Bezier solver, keyframe interpolation, `LottieThemeAdapter` Light/Dark palette mapping, opacity-gated `drawLayer` Canvas renderer |
| `LottiePlayerView.swift` | SwiftUI `TimelineView` playback host, `Equatable` `StaticLottieCanvas` (0% idle CPU when paused), and interactive scrubbing plate |

### `HaskellLearning/Theme/` (13 files) + `HaskellLearning/Shaders/` (1 Metal file)
| File | Responsibility |
| --- | --- |
| `EditorialTheme.swift` | Light (`柔白`), Dark (`墨夜`), High-Contrast, dynamic `UIColor`-backed `EditorialPalette`, and `EditorialRasterColors` UIKit tokens |
| `EditorialMotionAndTypography.swift` | Calibrated typography scale & spring/easing motion tokens |
| `EditorialInlineMarkdown.swift` | Two-tier cached O(n) inline Markdown renderer (Word Joiner protection, preserves Haskell `* -> *`) |
| `HaskellSyntaxHighlighter.swift` | Cached O(n) Haskell lexer & dynamic Light/Dark font-scale-invariant highlighter |
| `EditorialComponents.swift` | Shared archival cards, code plates, badges, and callouts |
| `EditorialConceptMediaCard.swift` | Concept figure plates (Manim HD video + interactive Lottie story beats) |
| `StudioShaderSurfaces.swift` | Metal shader bridges (`Shaders/StudioShaders.metal`) |
| `StudioLiquidControls.swift` | Tactile segmented controls, glass capsules, and toolbar surfaces |
| `StudioAppearanceControls.swift` | Theme, high-contrast, and font-scale popover controls |
| `StudioSidebarPrimitives.swift` | Unified sidebar headers, search field, and row chrome |
| `StudioInteractionPrimitives.swift` | Reusable press/hover/haptic interaction primitives |
| `StudioPixelWinterDiorama.swift` | Idle search-field pixel diorama animation engine |
| `StudioPixelWinterSprites.swift` | Sprite-sheet data tables (`extension PixelWinterDioramaRenderer`) |

### `HaskellLearning/Features/Reader/` (20 files)
| File | Responsibility |
| --- | --- |
| `ChapterReaderView.swift` | Chapter reader host, progress veil, lifecycle guards, floating folio pill |
| `ChapterReaderState.swift` | Isolated tap gate, block action router, and symbol inspection state |
| `ChapterPreparedModels.swift` | Pre-built value models for narrative, code, quiz, exercise, and media blocks |
| `ChapterExerciseExtractor.swift` | Pure (`Foundation`-only) `ExercisePracticeExtractor` blank-slot & distractor builder |
| `ChapterPreparedBuilder.swift` | Off-main-thread chapter preparation pipeline |
| `ChapterReaderUIKitBridges.swift` | Smooth scroll bridge, offset observer, and focus restoration |
| `ChapterCodeRasterEngine.swift` | High-speed CoreGraphics code-plate rasterization, zero-alloc render stamps & token hit-rect layout |
| `ChapterProseRasterEngine.swift` | CoreGraphics prose rasterization with inline code/bold runs, exact-width premeasure/prefetch & zero-alloc render stamps |
| `ReaderMonographLayout.swift` | Custom `UICollectionViewLayout` with O(log N) binary-searched frames, single-source metrics & reading-anchor preservation |
| `ReaderMonographCells.swift` | `ReaderBaseMonographCell` + 16 recycled pure-UIKit block cells (0 Auto Layout, 0 SwiftUI) covering ~92% of monograph scroll |
| `ReaderMonographCollectionView.swift` | Persistent `UICollectionView` representable, `UICollectionViewDataSourcePrefetching`, direct `UIScrollViewDelegate`, and 9 `UIHostingConfiguration` reuse IDs |
| `ChapterScrollCanvasView.swift` | Reader scroll canvas host wiring `ReaderMonographCollectionView`, ink overlay, folio pill & premeasure/prewarm |
| `ChapterReaderOverlays.swift` | Anchored symbol inspector card & Apple Books-style section scrubber popover |
| `ChapterMonographBlocksView.swift` | Narrative, opener, key-points, takeaways, cross-links, and footer blocks |
| `ChapterInteractiveBlocksView.swift` | Quizzes, fill-in-the-blank exercises, notes editor, and inline lab bridges |
| `ChapterSidebarState.swift` | Debounced chapter search state & scroll anchor helper |
| `ChapterSidebarView.swift` | Chapter navigation sidebar & stage grouping |
| `PencilScratchpadView.swift` | Full Apple Pencil scratchpad workspace |
| `ReaderInlineDoodleModels.swift` | Persisted inline PKDrawing doodle models |
| `ReaderInlineDoodleViews.swift` | Inline margin doodle canvases & floating Pencil tool dock |

### `HaskellLearning/Features/Typeclass/` (9 files)
| File | Responsibility |
| --- | --- |
| `TypeclassStudioState.swift` | Isolated coordinator, selection, filter, and sidebar motion state |
| `TypeclassSidebarView.swift` | Typeclass & Typed Holes sidebar navigation |
| `TypeclassGraphView.swift` | Detail host, floating specimen card, and camera pill controls |
| `TypeclassGPUGraphEngine.swift` | 120Hz 3-layer GPU `UIScrollView` compositing graph canvas & background prewarmer |
| `TypeclassCameraAndRenderCache.swift` | Camera geometry, drafting tile cache, and static/overlay bitmap renderer |
| `TypeclassSpecimenSheetView.swift` | Full archival Typeclass specimen monograph sheet |
| `TypedHolesWorkbenchView.swift` | Interactive Typed Holes unification workbench with auto-follow scroll |
| `GeckoTypeSignatureParser.swift` | Pure (`Foundation`-only) O(n) Haskell type-signature AST & function-order parser |
| `GeckoTypeSignatureDiagram.swift` | Visual GeckoGraph type-signature diagram views |

### `HaskellLearning/Features/Reduction/` (16 files)
| File | Responsibility |
| --- | --- |
| `ReductionLabView.swift` | Reduction Lab & Interactive Playgrounds split container |
| `ReductionSidebarView.swift` | Scenario & playground sidebar with fluid selection rows |
| `ReductionConceptMediaDrawer.swift` | Fixed-height trigger card presenting paired Manim MP4 / Lottie media in a native iPadOS `.sheet` with pinned close bar, single-active-card switcher, isolated Lottie leaf & serialized poster extraction |
| `ReductionStepperView.swift` | Step-by-step lazy vs strict reduction stepper host |
| `ReductionPreparedModels.swift` | Precomputed reduction steps, redex/contractum diffs, and Socratic prediction options |
| `ReductionHeroStageView.swift` | Animated reduction stage & transformation footer |
| `ReductVisualParser.swift` | Pure (`Foundation`-only) `ReductExpressionParser` (Alligator-Eggs / Reduct AST) |
| `ReductVisualRenderer.swift` | Depth-bounded (`maxDepth = 16`) visual Reduct expression renderer |
| `ReductionWorkbenchPanelsView.swift` | Prediction deck, transport controls, insight panel, and proof ledger |
| `InteractivePlaygroundsView.swift` | 5-playground router & shared precision scrubber |
| `CubeComposerLabView.swift` | Visual function-composition pipeline playground |
| `EnsoDataflowLabView.swift` | Pure functional dataflow graph playground |
| `OpticsLensLabView.swift` | Lens, Prism, and Traversal immutable-record playground |
| `StrudelRhythmLabView.swift` | Euclidean / cyclic rhythm pattern wheel playground |
| `StrudelSongModelsAndDSP.swift` | `StudioPureEvaluator` transforms, draft persistence, real-time polyphonic DSP & WAV renderer |
| `StrudelSongStudioView.swift` | Multi-instrument Strudel Song Studio sequencer UI |

### `HaskellLearning/Features/Hackage/` (4 files) & `HaskellLearning/Features/Mastery/` (2 files)
| File | Responsibility |
| --- | --- |
| `HackageCoordinatorAndState.swift` | Direct-jump coordinator (`pendingDirectIndexSignature`), bookmarks, and row state |
| `HackageSidebarView.swift` | Debounced search & paginated sidebar across Curated / Full Index / Packages |
| `HackageExplorerView.swift` | Split explorer container & scope toolbar |
| `HackageDetailDocsView.swift` | Curated signature, full-index symbol, and package documentation plates |
| `PatternsSidebarView.swift` | FP Patterns cheatsheet grouped sidebar |
| `PatternsCheatsheetView.swift` | Pattern detail plates & prepared presentation cache |

### `HaskellLearningWidget/` (4 top-level files, Swift 6.0)
| File | Responsibility |
| --- | --- |
| `HaskellLearningWidgetBundle.swift` | `@main` `WidgetBundle` registration |
| `DailyHaskellCardWidget.swift` | AppIntents (`FlipDailyCardIntent`, `NextDailyCardIntent`), timeline provider, editorial palette |
| `DailyCardWidgetLayouts.swift` | `.systemSmall`, `.systemMedium`, `.systemLarge`, and `.accessoryRectangular` layouts |
| `DailyCardStore.swift` | Pure (`Foundation`-only) 64-day coprime-stride (`gcd(23, 64) == 1`) non-repeating card engine |

---

## 3. Unit Test Moat (`HaskellLearningTests/`, 8 Suites / 51 Tests)

`HaskellLearningTests` is a hosted Simulator `XCTest` target (`com.apple.product-type.bundle.unit-test`, `GENERATE_INFOPLIST_FILE = YES`, zero `.entitlements`, zero impact on physical iPad signing) compiling `HaskellLearningTests/**/*.swift` plus `HaskellLearningWidget/DailyCardStore.swift`:

- `HoogleTypeCanonicalizerTests.swift` — `isTypeSignatureQuery` (24-row table), α-equivalence pairs, `reorderedFingerprint`, constraint order invariance, `canonicalizeAll`, malformed-input resilience (24 rows).
- `PreindexedHackageSearchTests.swift` — `normalizeTypeQuery` (20-row table + idempotence), real 62 curated / 13,336 index / 1,500 package ranking & filters, plus direct synthetic-fixture tests on `PreindexedHackageSearch.build*`.
- `SymbolTapLookupTests.swift` — `lookupSymbolForTap` covering Prelude `take` (`Int -> [a] -> [a]`), operators, qualified disambiguation (`M.fromList`, `T.toUpper`, `TIO.readFile`, `Gen.list`), unknown-symbol-under-known-alias `nil` guard, typeclasses attaching `hackageIndexSignature`, and case-class guard (22-row negative table).
- `DailyCardStoreTests.swift` — Coprime stride invariants, 3,650-day zero-consecutive-repeat & sliding 64-day bijection, negative ordinals & DST transitions, isolated `UserDefaults(suiteName:)` persistence, `lockScreenSignature` & deep-link URLs.
- `LottieEngineTests.swift` — `solveCubicBezier`, keyframe evaluation (scalar/vector/point/hold/separated/transform), `LottieThemeAdapter` Light/Dark & alpha invariance, full decode & finite evaluation of all 9 bundled `Resources/Lottie/*.json`.
- `CurriculumAndParsersTests.swift` — Zero-warning full decode of all 9 bundled JSON datasets, 28-node Kahn DAG acyclicity, deterministic non-overlapping `TypeclassLayoutEngine.compute`, `EditorialInlineMarkdown`, and `HaskellSyntaxHighlighter`.
- `PureEnginesExpansionTests.swift` — `ExercisePracticeExtractor` (determinism + all bundled chapter exercises), `GeckoTypeSignatureParser` (21-row table + all 28 typeclasses & 20 typed holes), `ReductExpressionParser` (constructs + all 234 reduction steps), and `StudioPureEvaluator` (`arp` unfolding, collision preservation, `every 2 rev`).
- `StrudelSongDSPTests.swift` — Lock-free SPSC event queue, 2048-point sine LUT accuracy, real-time polyphonic `StudioSongDSPState.renderCore` budget & WAV export verification.

---

## 4. Hard Architectural & Performance Invariants

1. **Zero `.matchedGeometryEffect(`**: Prohibited across the entire codebase to prevent SwiftUI geometry anchor glitches and scroll-hitch regressions on iPadOS.
2. **Zero `import CoreText`**: Prohibited across all targets (`verify_swift_project.py` enforces `ALLOWED_IMPORTS` per target); prose/code rasterization uses `UIKit` / `NSAttributedString` / `CoreGraphics`.
3. **120Hz ProMotion / A10X Isolation**: High-frequency animation/gesture/scroll state lives in dedicated micro-observables or `UIKit`/`CALayer` bridges (`TypeclassGPUGraphEngine` 3-layer `UIScrollView` compositing, `ReaderMonographCollectionView` + `ReaderMonographLayout` with 16 pure-UIKit recycled cells & 9 `UIHostingConfiguration` reuse IDs, `LottieEvaluator` opacity-gated `drawLayer`, and theme-invariant dynamic `UIColor` caches).
4. **Real-Time Audio Safety**: `StudioSongDSPState.renderCore` executes strictly lock-free/non-blocking (`queueLock.withLockIfAvailable`) with precomputed multiplicative decay factors and zero heap allocations on the CoreAudio render thread.
5. **Swift 6 Widget Target & Top-Level Layout**: `HaskellLearningWidgetExtension` compiles cleanly under Swift 6.0 strict concurrency with all widget `.swift` files at top level of `HaskellLearningWidget/` and zero App Group / `.entitlements` requirements.
6. **iPadOS 17.0 Compatibility & Global Filename Uniqueness**: All targets enforce `IPHONEOS_DEPLOYMENT_TARGET = 17.0` (zero unguarded iOS 18+/26+ APIs) and globally unique `.swift` basenames across `HaskellLearning/`, audited continuously by `scripts/verify_swift_project.py` and `scripts/verify_curriculum_contracts.py`.

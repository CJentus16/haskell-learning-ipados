import SwiftUI
import UIKit

// MARK: - WeChat Read-Style Inline Reader Doodle Model & Atomic Persistence

/// Active tool in the Reader inline doodle overlay.
public enum ReaderDoodleTool: String, Codable, CaseIterable, Identifiable, Sendable {
    case pen
    case highlighter
    case eraser

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pen: return "钢笔"
        case .highlighter: return "荧光笔"
        case .eraser: return "橡皮"
        }
    }

    public var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .eraser: return "eraser"
        }
    }

    public var defaultWidth: CGFloat {
        switch self {
        case .pen: return 2.4
        case .highlighter: return 18.0
        case .eraser: return 22.0
        }
    }
}

/// Two curated default ink presets (`黑色` & `红色`) plus a user-selected custom RGB color.
/// Automatically harmonizes across Light (柔白) and Dark (墨夜), and decodes legacy v1 presets gracefully.
public enum ReaderDoodleInkColor: String, Codable, Hashable, Identifiable, Sendable {
    case black
    case red
    case custom

    public static let defaultPresets: [ReaderDoodleInkColor] = [.black, .red]
    public static let defaultCustomHex: UInt32 = 0x2B4ACB

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .black: return "黑色"
        case .red: return "红色"
        case .custom: return "自选颜色"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "black", "ink":
            self = .black
        case "red", "rose":
            self = .red
        case "custom", "indigo", "sage":
            self = .custom
        default:
            self = .black
        }
    }

    public func swatchColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> Color {
        _ = tool
        switch self {
        case .black:
            return isDark ? Color(hex: 0xF0F2F7) : Color(hex: 0x181B22)
        case .red:
            return isDark ? Color(hex: 0xF06868) : Color(hex: 0xC83737)
        case .custom:
            return Color(hex: customHex ?? Self.defaultCustomHex)
        }
    }

    private static let adaptiveBlackSwatch = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 1.0)
            : UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 1.0)
    })

    private static let adaptiveRedSwatch = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 1.0)
            : UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 1.0)
    })

    /// Trait-adaptive swatch color (adapts natively in CoreAnimation with zero `palette.isDark` SwiftUI diff).
    public func adaptiveSwatchColor(for tool: ReaderDoodleTool, customHex: UInt32? = nil) -> Color {
        _ = tool
        switch self {
        case .black:
            return Self.adaptiveBlackSwatch
        case .red:
            return Self.adaptiveRedSwatch
        case .custom:
            return Color(hex: customHex ?? Self.defaultCustomHex)
        }
    }

    public func strokeColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> Color {
        switch tool {
        case .highlighter:
            switch self {
            case .black:
                return isDark ? Color(hex: 0xF0F2F7, alpha: 0.24) : Color(hex: 0x181B22, alpha: 0.18)
            case .red:
                return isDark ? Color(hex: 0xF06868, alpha: 0.26) : Color(hex: 0xC83737, alpha: 0.24)
            case .custom:
                return Color(hex: customHex ?? Self.defaultCustomHex, alpha: 0.26)
            }
        case .pen, .eraser:
            switch self {
            case .black:
                return isDark ? Color(hex: 0xF0F2F7, alpha: 0.92) : Color(hex: 0x181B22, alpha: 0.92)
            case .red:
                return isDark ? Color(hex: 0xF06868, alpha: 0.95) : Color(hex: 0xC83737, alpha: 0.95)
            case .custom:
                return Color(hex: customHex ?? Self.defaultCustomHex, alpha: 0.95)
            }
        }
    }

    public func strokeUIColor(for tool: ReaderDoodleTool, isDark: Bool, customHex: UInt32? = nil) -> UIColor {
        UIColor(strokeColor(for: tool, isDark: isDark, customHex: customHex))
    }

    public static func hexFromColor(_ color: Color) -> UInt32 {
        let uiColor = UIColor(color)
        if let srgb = CGColorSpace(name: CGColorSpace.sRGB),
           let converted = uiColor.cgColor.converted(to: srgb, intent: .defaultIntent, options: nil),
           let comps = converted.components,
           comps.count >= 3 {
            let ri = UInt32(min(max((comps[0] * 255.0).rounded(), 0), 255))
            let gi = UInt32(min(max((comps[1] * 255.0).rounded(), 0), 255))
            let bi = UInt32(min(max((comps[2] * 255.0).rounded(), 0), 255))
            return (ri << 16) | (gi << 8) | bi
        }
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ri = UInt32(min(max((r * 255.0).rounded(), 0), 255))
            let gi = UInt32(min(max((g * 255.0).rounded(), 0), 255))
            let bi = UInt32(min(max((b * 255.0).rounded(), 0), 255))
            return (ri << 16) | (gi << 8) | bi
        }
        var white: CGFloat = 0
        if uiColor.getWhite(&white, alpha: &a) {
            let wi = UInt32(min(max((white * 255.0).rounded(), 0), 255))
            return (wi << 16) | (wi << 8) | wi
        }
        return defaultCustomHex
    }
}

/// A single sample point anchored horizontally to the centered prose axis and vertically to chapter scroll content.
public struct ReaderInkPoint: Codable, Equatable, Hashable, Sendable {
    public let dxFromCenter: CGFloat
    public let contentY: CGFloat
    public let pressure: CGFloat

    public init(dxFromCenter: CGFloat, contentY: CGFloat, pressure: CGFloat) {
        self.dxFromCenter = dxFromCenter
        self.contentY = contentY
        self.pressure = pressure
    }
}

/// Persisted vector ink stroke with precomputed bounding box for O(1) viewport culling and fast eraser hit-testing.
public struct ReaderInkStroke: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let tool: ReaderDoodleTool
    public let colorId: ReaderDoodleInkColor
    public let customHex: UInt32?
    public let baseWidth: CGFloat
    public let minY: CGFloat
    public let maxY: CGFloat
    public let minDX: CGFloat
    public let maxDX: CGFloat
    public let points: [ReaderInkPoint]

    public init(
        id: UUID = UUID(),
        tool: ReaderDoodleTool,
        colorId: ReaderDoodleInkColor,
        customHex: UInt32? = nil,
        baseWidth: CGFloat,
        points: [ReaderInkPoint]
    ) {
        self.id = id
        self.tool = tool
        self.colorId = colorId
        self.customHex = colorId == .custom ? (customHex ?? ReaderDoodleInkColor.defaultCustomHex) : customHex
        self.baseWidth = baseWidth
        self.points = points

        var loY = CGFloat.greatestFiniteMagnitude
        var hiY = -CGFloat.greatestFiniteMagnitude
        var loDX = CGFloat.greatestFiniteMagnitude
        var hiDX = -CGFloat.greatestFiniteMagnitude

        for pt in points {
            if pt.contentY < loY { loY = pt.contentY }
            if pt.contentY > hiY { hiY = pt.contentY }
            if pt.dxFromCenter < loDX { loDX = pt.dxFromCenter }
            if pt.dxFromCenter > hiDX { hiDX = pt.dxFromCenter }
        }

        let pad = max(baseWidth * 0.5, 2.0)
        if points.isEmpty {
            self.minY = 0
            self.maxY = 0
            self.minDX = 0
            self.maxDX = 0
        } else {
            self.minY = loY - pad
            self.maxY = hiY + pad
            self.minDX = loDX - pad
            self.maxDX = hiDX + pad
        }
    }

    public func resolvedStrokeColor(isDark: Bool) -> Color {
        colorId.strokeColor(for: tool, isDark: isDark, customHex: customHex)
    }

    private enum CodingKeys: String, CodingKey {
        case id, tool, colorId, customHex, baseWidth, minY, maxY, minDX, maxDX, points
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(UUID.self, forKey: .id)
        let tool = try c.decode(ReaderDoodleTool.self, forKey: .tool)
        let rawColor = (try? c.decode(String.self, forKey: .colorId)) ?? "black"
        let decodedCustomHex = try c.decodeIfPresent(UInt32.self, forKey: .customHex)
        let resolvedColorId: ReaderDoodleInkColor
        let resolvedCustomHex: UInt32?
        switch rawColor {
        case "black", "ink":
            resolvedColorId = .black
            resolvedCustomHex = decodedCustomHex
        case "red", "rose":
            resolvedColorId = .red
            resolvedCustomHex = decodedCustomHex
        case "indigo":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? 0x2B4ACB
        case "sage":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? 0x1B7A5E
        case "custom":
            resolvedColorId = .custom
            resolvedCustomHex = decodedCustomHex ?? ReaderDoodleInkColor.defaultCustomHex
        default:
            resolvedColorId = .black
            resolvedCustomHex = decodedCustomHex
        }
        let baseWidth = try c.decode(CGFloat.self, forKey: .baseWidth)
        let points = try c.decode([ReaderInkPoint].self, forKey: .points)

        self.id = id
        self.tool = tool
        self.colorId = resolvedColorId
        self.customHex = resolvedCustomHex
        self.baseWidth = baseWidth
        self.points = points

        if let minY = try c.decodeIfPresent(CGFloat.self, forKey: .minY),
           let maxY = try c.decodeIfPresent(CGFloat.self, forKey: .maxY),
           let minDX = try c.decodeIfPresent(CGFloat.self, forKey: .minDX),
           let maxDX = try c.decodeIfPresent(CGFloat.self, forKey: .maxDX) {
            self.minY = minY
            self.maxY = maxY
            self.minDX = minDX
            self.maxDX = maxDX
        } else if points.isEmpty {
            self.minY = 0
            self.maxY = 0
            self.minDX = 0
            self.maxDX = 0
        } else {
            var loY = CGFloat.greatestFiniteMagnitude
            var hiY = -CGFloat.greatestFiniteMagnitude
            var loDX = CGFloat.greatestFiniteMagnitude
            var hiDX = -CGFloat.greatestFiniteMagnitude
            for pt in points {
                if pt.contentY < loY { loY = pt.contentY }
                if pt.contentY > hiY { hiY = pt.contentY }
                if pt.dxFromCenter < loDX { loDX = pt.dxFromCenter }
                if pt.dxFromCenter > hiDX { hiDX = pt.dxFromCenter }
            }
            let pad = max(baseWidth * 0.5, 2.0)
            self.minY = loY - pad
            self.maxY = hiY + pad
            self.minDX = loDX - pad
            self.maxDX = hiDX + pad
        }
    }
}

private struct ReaderDoodleFilePayload: Codable, Sendable {
    let version: Int
    let chapterId: Int
    let strokes: [ReaderInkStroke]
}

// MARK: - Isolated 120Hz Imperative Scroll Bridge (Zero SwiftUI Body Diff at 120Hz)

/// Pure imperative (non-`@Observable`) scroll coordinate bridge driving `ReaderPersistedInkUIView`
/// directly in UIKit CoreGraphics and providing exact document coordinates to `ReaderLiveDoodleUIView`.
/// Mutating scroll coordinates here NEVER invalidates any SwiftUI `View.body` at 120Hz!
@MainActor
public final class ReaderInkScrollBridge {
    public private(set) var contentOffsetY: CGFloat = 0
    public private(set) var viewportWidth: CGFloat = 960
    public private(set) var viewportHeight: CGFloat = 800

    private var scrollListeners: [UUID: (CGFloat, CGFloat, CGFloat) -> Void] = [:]

    public init() {}

    @discardableResult
    public func addImperativeScrollListener(
        _ listener: @escaping (CGFloat, CGFloat, CGFloat) -> Void
    ) -> UUID {
        let token = UUID()
        scrollListeners[token] = listener
        return token
    }

    public func removeImperativeScrollListener(_ token: UUID) {
        scrollListeners.removeValue(forKey: token)
    }

    public func notifyImperativeScroll(offsetY: CGFloat, viewportWidth: CGFloat, viewportHeight: CGFloat) {
        let snappedY = (offsetY * 2.0).rounded() / 2.0
        let snappedW = viewportWidth > 0 ? (viewportWidth * 2.0).rounded() / 2.0 : self.viewportWidth
        let snappedH = viewportHeight > 0 ? (viewportHeight * 2.0).rounded() / 2.0 : self.viewportHeight

        guard contentOffsetY != snappedY
            || self.viewportWidth != snappedW
            || self.viewportHeight != snappedH else {
            return
        }

        contentOffsetY = snappedY
        if snappedW > 0 { self.viewportWidth = snappedW }
        if snappedH > 0 { self.viewportHeight = snappedH }

        guard !scrollListeners.isEmpty else { return }
        for listener in scrollListeners.values {
            listener(contentOffsetY, self.viewportWidth, self.viewportHeight)
        }
    }

    public func update(offsetY: CGFloat, viewportWidth: CGFloat, viewportHeight: CGFloat) {
        notifyImperativeScroll(offsetY: offsetY, viewportWidth: viewportWidth, viewportHeight: viewportHeight)
    }

    public func reset() {
        notifyImperativeScroll(offsetY: 0, viewportWidth: viewportWidth, viewportHeight: viewportHeight)
    }
}

// MARK: - Per-Chapter Inline Doodle Store (Atomic JSON in Application Support/ReaderDoodles/)

@MainActor
@Observable
public final class ReaderDoodleStore {
    public private(set) var chapterId: Int = 0
    public private(set) var strokes: [ReaderInkStroke] = []
    public private(set) var renderRevision: Int = 0
    public private(set) var canUndo: Bool = false
    public private(set) var canRedo: Bool = false

    public var selectedTool: ReaderDoodleTool = .pen {
        didSet {
            if selectedTool == .pen || selectedTool == .highlighter {
                lastInkingTool = selectedTool
            }
        }
    }
    public var selectedColor: ReaderDoodleInkColor = .black
    public var customColorHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex
    /// When `true` (`手绘`), 1-finger drag and Apple Pencil both draw directly on content.
    /// When `false` (`翻页`), finger touches scroll natively while Apple Pencil STILL draws!
    public var allowsFingerDrawing: Bool = true
    public var isInkHidden: Bool = false

    public var hasStrokes: Bool { !strokes.isEmpty }
    public var strokeCount: Int { strokes.count }
    public var customColor: Color { Color(hex: customColorHex) }

    @ObservationIgnored private static let customColorHexKey = "haskell.reader.doodle.customColorHex"
    @ObservationIgnored public private(set) var lastInkingTool: ReaderDoodleTool = .pen
    @ObservationIgnored private var undoStack: [[ReaderInkStroke]] = []
    @ObservationIgnored private var redoStack: [[ReaderInkStroke]] = []
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var customColorSaveTask: Task<Void, Never>?
    @ObservationIgnored private var pendingCustomColorHex: UInt32?
    @ObservationIgnored private var loadedStrokesByChapter: [Int: [ReaderInkStroke]] = [:]
    @ObservationIgnored private var isDirty: Bool = false
    @ObservationIgnored private var hasPushedEraseSnapshot: Bool = false
    @ObservationIgnored private let maxUndoDepth: Int = 40

    public init() {
        if let saved = UserDefaults.standard.object(forKey: Self.customColorHexKey) as? Int, saved >= 0 {
            self.customColorHex = UInt32(saved & 0xFFFFFF)
        }
    }

    public func load(chapterId targetId: Int, deferred: Bool = false) {
        guard targetId > 0 else { return }
        if chapterId == targetId && (loadTask == nil || deferred) {
            return
        }

        if chapterId > 0 && chapterId != targetId && isDirty {
            flushSaveNow()
        }

        loadTask?.cancel()
        loadTask = nil
        saveTask?.cancel()
        saveTask = nil

        if chapterId != targetId {
            chapterId = targetId
        }
        undoStack.removeAll(keepingCapacity: true)
        redoStack.removeAll(keepingCapacity: true)
        if canUndo { canUndo = false }
        if canRedo { canRedo = false }
        isDirty = false

        // Warm in-memory hit: zero disk I/O and ZERO `@Observable` churn when both old & new chapters have 0 strokes!
        if let cached = loadedStrokesByChapter[targetId] {
            if cached.isEmpty && strokes.isEmpty {
                return
            }
            strokes = cached
            renderRevision &+= 1
            return
        }

        if !strokes.isEmpty {
            strokes = []
            renderRevision &+= 1
        }

        let priority: TaskPriority = deferred ? .utility : .userInitiated
        loadTask = Task(priority: priority) { [weak self] in
            if deferred {
                // Keep chapter-switch commit frame strictly free of disk I/O
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }
            let loaded = await Task.detached(priority: priority) {
                Self.loadStrokesFromDisk(chapterId: targetId)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.loadedStrokesByChapter[targetId] = loaded
            guard self.chapterId == targetId else { return }
            self.loadTask = nil
            if !loaded.isEmpty {
                if self.strokes.isEmpty {
                    self.strokes = loaded
                } else {
                    self.strokes = loaded + self.strokes
                }
                self.loadedStrokesByChapter[targetId] = self.strokes
                self.renderRevision &+= 1
            }
        }
    }

    public func appendStroke(_ stroke: ReaderInkStroke) {
        guard !stroke.points.isEmpty else { return }
        pushUndoSnapshot()
        strokes.append(stroke)
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        if isInkHidden {
            isInkHidden = false
        }
        isDirty = true
        renderRevision &+= 1
        scheduleSave()
    }

    public func beginEraseGesture() {
        hasPushedEraseSnapshot = false
    }

    public func endEraseGesture() {
        hasPushedEraseSnapshot = false
    }

    /// Erases any persisted strokes intersecting `(dx, contentY)` within `radius` pt.
    @discardableResult
    public func eraseStrokes(nearDx dx: CGFloat, contentY: CGFloat, radius: CGFloat = 16.0) -> Bool {
        guard !strokes.isEmpty else { return false }
        var remaining: [ReaderInkStroke] = []
        remaining.reserveCapacity(strokes.count)
        var erasedAny = false

        for stroke in strokes {
            let margin = radius + stroke.baseWidth * 0.55
            if contentY < stroke.minY - margin || contentY > stroke.maxY + margin ||
               dx < stroke.minDX - margin || dx > stroke.maxDX + margin {
                remaining.append(stroke)
                continue
            }

            if Self.strokeHitsPoint(stroke, dx: dx, contentY: contentY, threshold: margin) {
                erasedAny = true
            } else {
                remaining.append(stroke)
            }
        }

        guard erasedAny else { return false }

        if !hasPushedEraseSnapshot {
            pushUndoSnapshot()
            hasPushedEraseSnapshot = true
        }

        strokes = remaining
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        renderRevision &+= 1
        scheduleSave()
        return true
    }

    public func togglePenAndEraser() {
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        } else {
            selectedTool = .eraser
        }
    }

    public func selectColor(_ color: ReaderDoodleInkColor) {
        selectedColor = color
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        }
    }

    public func selectCustomColor(_ color: Color) {
        let hex = ReaderDoodleInkColor.hexFromColor(color)
        if customColorHex != hex {
            customColorHex = hex
            scheduleSaveCustomColorHex(hex)
        }
        selectedColor = .custom
        if selectedTool == .eraser {
            selectedTool = lastInkingTool
        }
    }

    private func scheduleSaveCustomColorHex(_ hex: UInt32) {
        pendingCustomColorHex = hex
        customColorSaveTask?.cancel()
        customColorSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            self.commitPendingCustomColorHex()
        }
    }

    private func commitPendingCustomColorHex() {
        customColorSaveTask?.cancel()
        customColorSaveTask = nil
        guard let hex = pendingCustomColorHex else { return }
        pendingCustomColorHex = nil
        UserDefaults.standard.set(Int(hex), forKey: Self.customColorHexKey)
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(strokes)
        if redoStack.count > maxUndoDepth {
            redoStack.removeFirst()
        }
        strokes = previous
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        syncHistoryFlags()
        renderRevision &+= 1
        scheduleSave()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(strokes)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        strokes = next
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = strokes
        }
        isDirty = true
        syncHistoryFlags()
        renderRevision &+= 1
        scheduleSave()
    }

    public func clearAll() {
        guard !strokes.isEmpty else { return }
        pushUndoSnapshot()
        strokes = []
        if chapterId > 0 {
            loadedStrokesByChapter[chapterId] = []
        }
        isDirty = true
        renderRevision &+= 1
        flushSaveNow()
    }

    public func flushSaveNow() {
        commitPendingCustomColorHex()
        saveTask?.cancel()
        saveTask = nil
        guard chapterId > 0, isDirty else { return }
        let targetId = chapterId
        let snapshot = strokes
        isDirty = false
        Task.detached(priority: .utility) {
            Self.writeStrokesToDisk(snapshot, chapterId: targetId)
        }
    }

    public func cancelPendingWork() {
        loadTask?.cancel()
        loadTask = nil
        flushSaveNow()
    }

    private func pushUndoSnapshot() {
        undoStack.append(strokes)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll(keepingCapacity: true)
        syncHistoryFlags()
    }

    private func syncHistoryFlags() {
        let nextUndo = !undoStack.isEmpty
        let nextRedo = !redoStack.isEmpty
        if canUndo != nextUndo { canUndo = nextUndo }
        if canRedo != nextRedo { canRedo = nextRedo }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let targetId = chapterId
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 360_000_000)
            guard !Task.isCancelled, let self, self.chapterId == targetId else { return }
            let snapshot = self.strokes
            self.isDirty = false
            await Task.detached(priority: .utility) {
                Self.writeStrokesToDisk(snapshot, chapterId: targetId)
            }.value
        }
    }

    private static func strokeHitsPoint(
        _ stroke: ReaderInkStroke,
        dx: CGFloat,
        contentY: CGFloat,
        threshold: CGFloat
    ) -> Bool {
        let pts = stroke.points
        guard !pts.isEmpty else { return false }
        let threshSq = threshold * threshold

        if pts.count == 1 {
            let ddx = dx - pts[0].dxFromCenter
            let ddy = contentY - pts[0].contentY
            return (ddx * ddx + ddy * ddy) <= threshSq
        }

        for i in 0..<(pts.count - 1) {
            let a = pts[i]
            let b = pts[i + 1]
            let segX = b.dxFromCenter - a.dxFromCenter
            let segY = b.contentY - a.contentY
            let lenSq = segX * segX + segY * segY
            let t: CGFloat
            if lenSq > 0.0001 {
                t = min(max(((dx - a.dxFromCenter) * segX + (contentY - a.contentY) * segY) / lenSq, 0), 1)
            } else {
                t = 0
            }
            let projX = a.dxFromCenter + t * segX
            let projY = a.contentY + t * segY
            let distX = dx - projX
            let distY = contentY - projY
            if (distX * distX + distY * distY) <= threshSq {
                return true
            }
        }
        return false
    }

    nonisolated private static func doodlesDirectoryURL() -> URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("ReaderDoodles", isDirectory: true)
    }

    nonisolated private static func fileURL(for chapterId: Int) -> URL? {
        doodlesDirectoryURL()?.appendingPathComponent("chapter_\(chapterId).json")
    }

    nonisolated private static func loadStrokesFromDisk(chapterId: Int) -> [ReaderInkStroke] {
        guard let url = fileURL(for: chapterId),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(ReaderDoodleFilePayload.self, from: data) else {
            return []
        }
        return payload.strokes
    }

    nonisolated private static func writeStrokesToDisk(_ strokes: [ReaderInkStroke], chapterId: Int) {
        guard let dir = doodlesDirectoryURL(),
              let url = fileURL(for: chapterId) else {
            return
        }
        if strokes.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let payload = ReaderDoodleFilePayload(version: 1, chapterId: chapterId, strokes: strokes)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: .atomic)
        } catch {
            // Best-effort atomic persistence; avoid crashing UI on storage errors
        }
    }
}


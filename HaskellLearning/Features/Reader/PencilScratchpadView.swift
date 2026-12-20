import PencilKit
import SwiftUI
import UIKit

// MARK: - Scratchpad Paper Style

private enum ScratchpadPaperStyle: String, CaseIterable, Identifiable {
    case dotGrid
    case squareGrid
    case lined
    case blank

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dotGrid: return "点阵"
        case .squareGrid: return "方格"
        case .lined: return "横线"
        case .blank: return "空白"
        }
    }

    var systemImage: String {
        switch self {
        case .dotGrid: return "circle.grid.3x3"
        case .squareGrid: return "grid"
        case .lined: return "line.3.horizontal"
        case .blank: return "rectangle"
        }
    }
}

// MARK: - Pencil Scratchpad Persistence

public enum ScratchpadStorage {
    public static func fileURL(for chapterId: Int) -> URL? {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing")
    }

    public static func hasSavedDrawing(for chapterId: Int) -> Bool {
        guard let url = fileURL(for: chapterId),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attrs[.size] as? NSNumber else {
            return false
        }
        return fileSize.intValue > 0
    }

    public static func loadDrawing(for chapterId: Int) -> PKDrawing {
        guard let url = fileURL(for: chapterId),
              let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data) else {
            return PKDrawing()
        }
        return drawing
    }

    public static func saveDrawing(_ drawing: PKDrawing, for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        if drawing.strokes.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let data = drawing.dataRepresentation()
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func writeDrawingData(_ data: Data?, for chapterId: Int) {
        guard let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing") else {
            return
        }
        guard let data, !data.isEmpty else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func loadDrawingAsync(for chapterId: Int) async -> PKDrawing? {
        guard let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("scratchpad_ch\(chapterId).pkdrawing"),
              FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        guard let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data),
              !drawing.strokes.isEmpty else {
            return nil
        }
        return drawing
    }

    public static func clearDrawing(for chapterId: Int) {
        guard let url = fileURL(for: chapterId) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Pencil Scratchpad View

public struct PencilScratchpadView: View {
    public let chapterId: Int

    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var canvasController = PencilCanvasController()
    @State private var paperStyle: ScratchpadPaperStyle = .dotGrid
    @State private var isEraserActive: Bool = false
    @State private var canUndo: Bool = false
    @State private var canRedo: Bool = false
    @State private var strokeCount: Int = 0
    @State private var showClearConfirmation: Bool = false
    @State private var toastMessage: String? = nil
    @State private var toastDismissTask: Task<Void, Never>? = nil
    @State private var shareImageItem: ShareImagePayload? = nil

    public init(chapterId: Int) {
        self.chapterId = chapterId
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                // Paper / Ink surface + subtle grid or lined paper texture (GPU-cached & Equatable)
                ScratchpadPaperBackground(style: paperStyle, palette: palette)
                    .equatable()
                    .ignoresSafeArea(edges: .bottom)

                // PencilKit drawing surface
                PencilKitCanvasRepresentable(
                    chapterId: chapterId,
                    controller: canvasController,
                    isDarkTheme: palette.isDark,
                    isEraserActive: $isEraserActive,
                    canUndo: $canUndo,
                    canRedo: $canRedo,
                    strokeCount: $strokeCount
                )
                .ignoresSafeArea(edges: .bottom)
                .accessibilityLabel("第 \(chapterId) 章 Apple Pencil 推导草稿画布")
                .accessibilityHint("支持 Apple Pencil 与手指书写，双击 Apple Pencil 可快速切换画笔与橡皮擦")

                // Subtle empty canvas guide
                if strokeCount == 0 {
                    VStack(spacing: 8) {
                        Image(systemName: "applepencil.and.scribble")
                            .font(.title2)
                            .foregroundStyle(palette.mutedInk.opacity(0.65))
                        Text("在此自由演算类型签名、λ 归约树或草图")
                            .font(EditorialFonts.captionProse)
                            .foregroundStyle(palette.mutedInk.opacity(0.85))
                        Text("支持 Apple Pencil（双击切换橡皮擦）与手指书写 · 自动按章节本地保存")
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.mutedInk.opacity(0.65))
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .padding(.top, 28)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

                // Ephemeral copy/export status pill
                if let toastMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.verified)
                        Text(toastMessage)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                            .foregroundStyle(palette.ink)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(palette.folio)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.verified.opacity(palette.isHighContrast ? 0.8 : 0.45), lineWidth: 1.25)
                    )
                    .padding(.top, 14)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .accessibilityLabel(toastMessage)
                }
            }
            .navigationTitle("第 \(String(format: "%02d", chapterId)) 章 · 草稿纸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.folio, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        canvasController.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(!canUndo)
                    .keyboardShortcut("z", modifiers: .command)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("撤销笔迹")

                    Button {
                        canvasController.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(!canRedo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重做笔迹")

                    Button {
                        canvasController.togglePenEraser(isDarkTheme: palette.isDark)
                    } label: {
                        Label(
                            isEraserActive ? "橡皮擦" : "钢笔",
                            systemImage: isEraserActive ? "eraser.fill" : "pencil.tip"
                        )
                        .labelStyle(.iconOnly)
                        .foregroundStyle(isEraserActive ? palette.warn : palette.accent)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isEraserActive ? "当前为橡皮擦，轻点切换回钢笔" : "当前为钢笔，轻点切换至橡皮擦")

                    Menu {
                        ForEach(ScratchpadPaperStyle.allCases) { style in
                            Button {
                                paperStyle = style
                            } label: {
                                Label(
                                    style.label,
                                    systemImage: paperStyle == style ? "checkmark" : style.systemImage
                                )
                            }
                        }
                    } label: {
                        Image(systemName: paperStyle.systemImage)
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("切换纸张底纹，当前为\(paperStyle.label)")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        showClearConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(strokeCount == 0)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("清空本章草稿纸")

                    Menu {
                        Button {
                            copyDrawingAsPNG()
                        } label: {
                            Label("复制为 PNG 图片", systemImage: "doc.on.doc")
                        }

                        Button {
                            prepareSharePNG()
                        } label: {
                            Label("导出 / 分享 PNG", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(strokeCount == 0)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("导出或复制草稿 PNG")

                    Button {
                        canvasController.saveNow(for: chapterId)
                        dismiss()
                    } label: {
                        Text("完成")
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("保存并关闭草稿纸")
                }
            }
            .confirmationDialog(
                "清空第 \(String(format: "%02d", chapterId)) 章草稿纸？",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("清空全部笔迹", role: .destructive) {
                    canvasController.clear(for: chapterId)
                    showToast("已清空本章草稿纸")
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("此操作会清除当前章节已保存的手写笔迹。")
            }
            .sheet(item: $shareImageItem) { payload in
                ActivityShareSheet(items: [payload.image])
                    .presentationDetents([.medium, .large])
            }
            .onDisappear {
                toastDismissTask?.cancel()
                canvasController.saveNow(for: chapterId)
            }
        }
    }

    // MARK: - PNG Export & Copy

    private func renderCurrentDrawingImage() -> UIImage? {
        canvasController.renderCompositePNG(
            paperStyle: paperStyle,
            palette: palette,
            scale: max(displayScale, 2.0)
        )
    }

    private func copyDrawingAsPNG() {
        guard let image = renderCurrentDrawingImage() else {
            showToast("当前画布为空")
            return
        }
        UIPasteboard.general.image = image
        showToast("已复制草稿 PNG 到剪贴板")
    }

    private func prepareSharePNG() {
        guard let image = renderCurrentDrawingImage() else {
            showToast("当前画布为空")
            return
        }
        shareImageItem = ShareImagePayload(image: image)
    }

    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        if reduceMotion {
            toastMessage = message
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                toastMessage = message
            }
        }
        toastDismissTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if reduceMotion {
                    toastMessage = nil
                } else {
                    withAnimation(.easeOut(duration: 0.25)) {
                        toastMessage = nil
                    }
                }
            }
        }
    }
}

// MARK: - Share Payload & UIKit Share Sheet

private struct ShareImagePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Paper / Ink Grid & Lined Background

private struct ScratchpadPaperBackground: View, Equatable {
    let style: ScratchpadPaperStyle
    let palette: EditorialPalette

    var body: some View {
        ZStack {
            palette.canvas

            if style != .blank {
                Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                    let ruleColor = palette.hairline
                    switch style {
                    case .dotGrid:
                        let step: CGFloat = 28
                        let dotSize: CGFloat = 2.0
                        let half = dotSize / 2
                        var dotsPath = Path()
                        var y: CGFloat = step
                        while y < size.height {
                            var x: CGFloat = step
                            while x < size.width {
                                dotsPath.addEllipse(in: CGRect(x: x - half, y: y - half, width: dotSize, height: dotSize))
                                x += step
                            }
                            y += step
                        }
                        context.fill(dotsPath, with: .color(ruleColor))

                    case .squareGrid:
                        let step: CGFloat = 32
                        var path = Path()
                        var x: CGFloat = step
                        while x < size.width {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: size.height))
                            x += step
                        }
                        var y: CGFloat = step
                        while y < size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                            y += step
                        }
                        context.stroke(path, with: .color(ruleColor), lineWidth: 0.75)

                    case .lined:
                        let step: CGFloat = 34
                        var path = Path()
                        var y: CGFloat = step * 1.5
                        while y < size.height {
                            path.move(to: CGPoint(x: 24, y: y))
                            path.addLine(to: CGPoint(x: size.width - 24, y: y))
                            y += step
                        }
                        context.stroke(path, with: .color(ruleColor), lineWidth: 0.85)

                        // Subtle editorial left margin rule
                        var marginPath = Path()
                        marginPath.move(to: CGPoint(x: 56, y: 0))
                        marginPath.addLine(to: CGPoint(x: 56, y: size.height))
                        context.stroke(
                            marginPath,
                            with: .color(palette.accent.opacity(palette.isDark ? 0.20 : 0.16)),
                            lineWidth: 1.0
                        )

                    case .blank:
                        break
                    }
                }
                .drawingGroup()
            }
        }
    }
}

// MARK: - Pencil Canvas Controller

@MainActor
private final class PencilCanvasController {
    weak var canvasView: PKCanvasView?
    var lastInkingTool: PKTool = PKInkingTool(.pen, color: UIColor(red: 0.10, green: 0.11, blue: 0.12, alpha: 1), width: 3.5)
    var onStateSync: (@MainActor () -> Void)?
    var onCancelPendingSave: (() -> Void)?

    func undo() {
        canvasView?.undoManager?.undo()
        onStateSync?()
    }

    func redo() {
        canvasView?.undoManager?.redo()
        onStateSync?()
    }

    func clear(for chapterId: Int) {
        guard let canvasView else { return }
        onCancelPendingSave?()
        canvasView.drawing = PKDrawing()
        ScratchpadStorage.clearDrawing(for: chapterId)
        onStateSync?()
    }

    func saveNow(for chapterId: Int) {
        guard let canvasView else { return }
        onCancelPendingSave?()
        let data = canvasView.drawing.strokes.isEmpty ? nil : canvasView.drawing.dataRepresentation()
        ScratchpadStorage.writeDrawingData(data, for: chapterId)
    }

    func togglePenEraser(isDarkTheme: Bool) {
        guard let canvasView else { return }
        if canvasView.tool is PKEraserTool {
            canvasView.tool = lastInkingTool
        } else {
            if canvasView.tool is PKInkingTool {
                lastInkingTool = canvasView.tool
            } else {
                let inkColor: UIColor = isDarkTheme
                    ? UIColor(red: 0.925, green: 0.918, blue: 0.894, alpha: 1)
                    : UIColor(red: 0.102, green: 0.106, blue: 0.118, alpha: 1)
                lastInkingTool = PKInkingTool(.pen, color: inkColor, width: 3.5)
            }
            canvasView.tool = PKEraserTool(.vector)
        }
        onStateSync?()
    }

    func renderCompositePNG(
        paperStyle: ScratchpadPaperStyle,
        palette: EditorialPalette,
        scale: CGFloat
    ) -> UIImage? {
        guard let canvasView else { return nil }
        let drawing = canvasView.drawing
        guard !drawing.strokes.isEmpty else { return nil }

        let bounds = canvasView.bounds.isEmpty
            ? CGRect(origin: .zero, size: CGSize(width: 1024, height: 768))
            : canvasView.bounds
        let exportRect = bounds.union(drawing.bounds.insetBy(dx: -32, dy: -32))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: exportRect.size, format: format)
        let bgColor = UIColor(palette.canvas)
        let ruleColor = UIColor(palette.hairline)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            bgColor.setFill()
            cg.fill(CGRect(origin: .zero, size: exportRect.size))

            // Draw matching paper texture
            cg.setStrokeColor(ruleColor.cgColor)
            cg.setFillColor(ruleColor.cgColor)
            switch paperStyle {
            case .dotGrid:
                let step: CGFloat = 28
                var y: CGFloat = step
                while y < exportRect.height {
                    var x: CGFloat = step
                    while x < exportRect.width {
                        cg.fillEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        x += step
                    }
                    y += step
                }
            case .squareGrid:
                let step: CGFloat = 32
                cg.setLineWidth(0.75)
                var x: CGFloat = step
                while x < exportRect.width {
                    cg.move(to: CGPoint(x: x, y: 0))
                    cg.addLine(to: CGPoint(x: x, y: exportRect.height))
                    x += step
                }
                var y: CGFloat = step
                while y < exportRect.height {
                    cg.move(to: CGPoint(x: 0, y: y))
                    cg.addLine(to: CGPoint(x: exportRect.width, y: y))
                    y += step
                }
                cg.strokePath()
            case .lined:
                let step: CGFloat = 34
                cg.setLineWidth(0.85)
                var y: CGFloat = step * 1.5
                while y < exportRect.height {
                    cg.move(to: CGPoint(x: 24, y: y))
                    cg.addLine(to: CGPoint(x: exportRect.width - 24, y: y))
                    y += step
                }
                cg.strokePath()
            case .blank:
                break
            }

            let drawingImage = drawing.image(from: exportRect, scale: scale)
            drawingImage.draw(in: CGRect(origin: .zero, size: exportRect.size))
        }
    }
}

// MARK: - PencilKit UIViewRepresentable

private struct PencilKitCanvasRepresentable: UIViewRepresentable {
    let chapterId: Int
    let controller: PencilCanvasController
    let isDarkTheme: Bool
    @Binding var isEraserActive: Bool
    @Binding var canUndo: Bool
    @Binding var canRedo: Bool
    @Binding var strokeCount: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput
        canvas.alwaysBounceVertical = false
        canvas.alwaysBounceHorizontal = false
        canvas.overrideUserInterfaceStyle = isDarkTheme ? .dark : .light

        let defaultInkColor: UIColor = isDarkTheme
            ? UIColor(red: 0.925, green: 0.918, blue: 0.894, alpha: 1)
            : UIColor(red: 0.102, green: 0.106, blue: 0.118, alpha: 1)
        let defaultTool = PKInkingTool(.pen, color: defaultInkColor, width: 3.5)
        canvas.tool = defaultTool
        controller.lastInkingTool = defaultTool

        // Attach delegate before async restore
        canvas.delegate = context.coordinator

        // Attach Apple Pencil double-tap interaction
        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        canvas.addInteraction(pencilInteraction)

        // Attach PKToolPicker (iPadOS 17+ retained instance)
        let toolPicker = context.coordinator.toolPicker
        toolPicker.addObserver(canvas)
        toolPicker.addObserver(context.coordinator)
        toolPicker.setVisible(true, forFirstResponder: canvas)

        controller.canvasView = canvas
        controller.onStateSync = { [weak coordinator = context.coordinator, weak canvas] in
            guard let coordinator, let canvas else { return }
            coordinator.syncState(from: canvas)
        }
        controller.onCancelPendingSave = { [weak coordinator = context.coordinator] in
            coordinator?.cancelPendingSave()
        }

        // Load persisted chapter drawing off the main thread so sheet presentation stays 120fps
        let targetChapterId = chapterId
        let coordinator = context.coordinator
        coordinator.loadTask = Task { @MainActor [weak canvas, weak coordinator] in
            let loaded = await Task.detached(priority: .userInitiated) {
                await ScratchpadStorage.loadDrawingAsync(for: targetChapterId)
            }.value
            guard !Task.isCancelled, let canvas, let coordinator else { return }
            if let loaded, canvas.drawing.strokes.isEmpty {
                coordinator.isApplyingLoadedDrawing = true
                canvas.drawing = loaded
                coordinator.isApplyingLoadedDrawing = false
            }
            canvas.becomeFirstResponder()
            coordinator.syncState(from: canvas)
        }

        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        let desiredStyle: UIUserInterfaceStyle = isDarkTheme ? .dark : .light
        if uiView.overrideUserInterfaceStyle != desiredStyle {
            uiView.overrideUserInterfaceStyle = desiredStyle
        }
    }

    static func dismantleUIView(_ uiView: PKCanvasView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        coordinator.cancelPendingSave()
        let data = uiView.drawing.strokes.isEmpty ? nil : uiView.drawing.dataRepresentation()
        let chapterId = coordinator.parent.chapterId
        Task.detached(priority: .utility) {
            ScratchpadStorage.writeDrawingData(data, for: chapterId)
        }
        coordinator.toolPicker.setVisible(false, forFirstResponder: uiView)
        coordinator.toolPicker.removeObserver(uiView)
        coordinator.toolPicker.removeObserver(coordinator)
        uiView.resignFirstResponder()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver, UIPencilInteractionDelegate {
        var parent: PencilKitCanvasRepresentable
        let toolPicker = PKToolPicker()
        var loadTask: Task<Void, Never>?
        var pendingSaveTask: Task<Void, Never>?
        var isApplyingLoadedDrawing: Bool = false

        init(parent: PencilKitCanvasRepresentable) {
            self.parent = parent
        }

        func cancelPendingSave() {
            pendingSaveTask?.cancel()
            pendingSaveTask = nil
        }

        @MainActor
        func syncState(from canvasView: PKCanvasView) {
            let undoAvailable = canvasView.undoManager?.canUndo ?? false
            let redoAvailable = canvasView.undoManager?.canRedo ?? false
            let count = canvasView.drawing.strokes.count
            let eraserOn = canvasView.tool is PKEraserTool

            if parent.canUndo != undoAvailable {
                parent.canUndo = undoAvailable
            }
            if parent.canRedo != redoAvailable {
                parent.canRedo = redoAvailable
            }
            if parent.strokeCount != count {
                parent.strokeCount = count
            }
            if parent.isEraserActive != eraserOn {
                parent.isEraserActive = eraserOn
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isApplyingLoadedDrawing else { return }
            let chapterId = parent.chapterId
            let drawing = canvasView.drawing
            let isEmpty = drawing.strokes.isEmpty

            // Debounce disk I/O off the main thread so Apple Pencil strokes stay zero-latency
            pendingSaveTask?.cancel()
            pendingSaveTask = Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled else { return }
                await Task.detached(priority: .utility) {
                    let data = isEmpty ? nil : drawing.dataRepresentation()
                    ScratchpadStorage.writeDrawingData(data, for: chapterId)
                }.value
            }

            Task { @MainActor in
                self.syncState(from: canvasView)
            }
        }

        func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) {
            let selected = toolPicker.selectedTool
            Task { @MainActor in
                guard let canvasView = self.parent.controller.canvasView else { return }
                if selected is PKInkingTool {
                    self.parent.controller.lastInkingTool = selected
                }
                self.syncState(from: canvasView)
            }
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor in
                self.parent.controller.togglePenEraser(isDarkTheme: self.parent.isDarkTheme)
            }
        }
    }
}

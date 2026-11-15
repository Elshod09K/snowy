import AppKit
import MetalKit

/// A thin lip of the floor's snow drawn in front of the decorations, inside the desktop
/// panel, so trees, houses and snowmen stand in the snow: most of it behind them, a little in
/// front. It is a strip along the bottom of the display, redrawn by the main renderer.
@MainActor
final class FloorLip: NSObject, MTKViewDelegate {
    /// How much of the drift's depth lies in front of a decoration.
    static let fraction: CGFloat = 0.3

    let view: MTKView
    private let width: CGFloat
    private var encodeFrame: ((MTLRenderPassDescriptor, CAMetalDrawable) -> Void)?
    private var shown = false
    private var scale: CGFloat = 1
    /// Height of the strip in points, measured up from the bottom of the display.
    private(set) var stripHeight: CGFloat = 0
    var isActive: Bool { shown && stripHeight > 0 }

    init(device: MTLDevice, width: CGFloat) {
        self.width = width
        view = MTKView(frame: .zero, device: device)
        super.init()
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = false
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.framebufferOnly = true
        view.depthStencilPixelFormat = .invalid
        view.sampleCount = 1
        view.delegate = self
        view.isHidden = true
        view.layer?.isOpaque = false
        if let layer = view.layer as? CAMetalLayer {
            layer.isOpaque = false
            layer.maximumDrawableCount = 2
            layer.presentsWithTransaction = false
        }
    }

    func apply(show: Bool, scale: CGFloat) {
        shown = show
        self.scale = scale
        refresh()
    }

    /// Grows and shrinks in coarse steps, so the view is not resized every frame.
    func setSnowDepth(_ depth: CGFloat) {
        let step: CGFloat = 24
        let wanted = depth > 0.5 ? ((depth * Self.fraction + 4) / step).rounded(.up) * step : 0
        guard wanted != stripHeight else { return }
        stripHeight = wanted
        refresh()
    }

    private func refresh() {
        guard isActive else {
            if !view.isHidden {
                view.isHidden = true
                view.releaseDrawables()
            }
            return
        }
        let frame = CGRect(x: 0, y: 0, width: width, height: stripHeight)
        if view.frame != frame { view.frame = frame }
        let drawableSize = CGSize(width: max(1, (frame.width * scale).rounded(.down)),
                                  height: max(1, (frame.height * scale).rounded(.down)))
        if view.drawableSize != drawableSize { view.drawableSize = drawableSize }
        if view.isHidden { view.isHidden = false }
    }

    /// One manual draw per main frame supplies a fresh drawable without another display link.
    func renderFrame(_ encode: @escaping (MTLRenderPassDescriptor, CAMetalDrawable) -> Void) {
        guard isActive else { return }
        encodeFrame = encode
        defer { encodeFrame = nil }
        view.draw()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let encodeFrame,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        encodeFrame(pass, drawable)
    }
}

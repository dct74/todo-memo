import AppKit
import SwiftUI
import TodoMemoCore

/// Liquid Glass (macOS 26) or popover vibrancy (older), used as a background
/// layer behind SwiftUI content.
public struct GlassBackground: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = PanelStyle.cornerRadius
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = PanelStyle.cornerRadius
        effect.layer?.masksToBounds = true
        return effect
    }

    public func updateNSView(_ view: NSView, context: Context) {}
}

/// Corner radius shared by the glass and the content clip, so they match.
public enum PanelStyle {
    public static let cornerRadius: CGFloat = 12
}

/// Reports a view's height so a panel can size its window exactly to it.
public struct HeightReporter: View {
    public var onChange: (CGFloat) -> Void

    public init(onChange: @escaping (CGFloat) -> Void) {
        self.onChange = onChange
    }

    public var body: some View {
        GeometryReader { proxy in
            Color.clear
                .onAppear { onChange(proxy.size.height) }
                .onChange(of: proxy.size.height) { _, height in onChange(height) }
        }
    }
}

import MoriKit
import SwiftUI

/// A before/after comparison with a draggable divider.
///
/// Labels follow the SwiftUI environment locale (English and Japanese are provided); force a language with
/// `.environment(\.locale, Locale(identifier: "ja"))`.
///
/// `before` shows on the left of the divider and `after` on the right. Both closures should
/// fill the space they are given, for example `Image(...).resizable().scaledToFit()`.
/// `imageSize` is the pixel size of the (shared) aspect-fit image, used to place the divider
/// and labels over the picture. `overlay` is drawn above both sides and below the divider.
public struct BeforeAfterView<Before: View, After: View, Overlay: View>: View {
    private let imageSize: CGSize
    private let before: Before
    private let after: After
    private let overlay: Overlay
    private let showsLabels: Bool

    @State private var split: CGFloat = 0.5
    @Environment(\.locale) private var locale

    public init(imageSize: CGSize,
                showsLabels: Bool = true,
                @ViewBuilder before: () -> Before,
                @ViewBuilder after: () -> After,
                @ViewBuilder overlay: () -> Overlay) {
        self.imageSize = imageSize
        self.showsLabels = showsLabels
        self.before = before()
        self.after = after()
        self.overlay = overlay()
    }

    public var body: some View {
        let strings = MoriStrings(locale: locale)
        return GeometryReader { geo in
            let display = FaceGeometry.displayRect(forImageSize: imageSize, in: geo.size)
            let x = display.minX + split * display.width
            ZStack {
                after
                before.mask(alignment: .leading) { Rectangle().frame(width: x) }
                overlay
                Rectangle().fill(.white).frame(width: 3, height: display.height)
                    .shadow(radius: 2).position(x: x, y: geo.size.height / 2)
                Image(systemName: "arrow.left.and.right.circle.fill")
                    .font(.system(size: 34)).foregroundStyle(.white).shadow(radius: 3)
                    .position(x: x, y: geo.size.height / 2)
                    .accessibilityLabel(strings.dividerA11y)
                if showsLabels {
                    label(strings.before).position(x: display.minX + 36, y: display.minY + 16)
                    label(strings.after).position(x: display.maxX - 36, y: display.minY + 16)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard display.width > 0 else { return }
                split = min(max((g.location.x - display.minX) / display.width, 0), 1)
            })
        }
    }

    private func label(_ s: String) -> some View {
        Text(s).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
            .background(.regularMaterial, in: Capsule())
    }
}

extension BeforeAfterView where Overlay == EmptyView {
    public init(imageSize: CGSize,
                showsLabels: Bool = true,
                @ViewBuilder before: () -> Before,
                @ViewBuilder after: () -> After) {
        self.init(imageSize: imageSize, showsLabels: showsLabels, before: before, after: after) { EmptyView() }
    }
}

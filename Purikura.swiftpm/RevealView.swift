import SwiftUI

/// 種明かし: before/after wipe, distortion mesh, moved landmarks, and per-face numbers.
struct RevealView: View {
    let image: UIImage
    let edited: UIImage?
    let faces: [DetectedFace]
    let settings: BeautySettings
    let reveal: RevealRenderer

    @State private var split: CGFloat = 0.5
    @State private var showMesh = true
    @State private var showMoved = true

    var body: some View {
        VStack(spacing: 8) {
            wipe
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Toggle(L.mesh, isOn: $showMesh)
                Toggle(L.landmarks, isOn: $showMoved)
            }
            .padding(.horizontal)
            cards
        }
        .padding(.top, 4)
    }

    // MARK: Wipe

    private var wipe: some View {
        GeometryReader { geo in
            let display = FaceGeometry.displayRect(forImageSize: image.size, in: geo.size)
            let x = display.minX + split * display.width
            ZStack {
                ZStack {
                    Image(uiImage: edited ?? image).resizable().scaledToFit()
                    if showMesh, let mesh = reveal.meshImage {
                        Image(uiImage: mesh).resizable().scaledToFit()
                    }
                }
                Image(uiImage: image).resizable().scaledToFit()
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                if showMoved, let r = reveal.result {
                    MovedLandmarkOverlay(faces: faces, moved: r.movedLandmarks, imageSize: image.size)
                }
                Rectangle().fill(.white).frame(width: 3, height: display.height)
                    .shadow(radius: 2).position(x: x, y: geo.size.height / 2)
                Image(systemName: "arrow.left.and.right.circle.fill")
                    .font(.system(size: 34)).foregroundStyle(.white).shadow(radius: 3)
                    .position(x: x, y: geo.size.height / 2)
                    .accessibilityLabel(L.wipeHandleA11y)
                label(L.before).position(x: display.minX + 36, y: display.minY + 16)
                label(L.after).position(x: display.maxX - 36, y: display.minY + 16)
                if reveal.isBusy {
                    ProgressView(L.rendering).padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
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

    // MARK: Cards

    private var cards: some View {
        VStack(spacing: 6) {
            if settings.isIdentity {
                Text(L.moveSliders).font(.footnote).foregroundStyle(.secondary)
            } else if let r = reveal.result {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(r.faces.enumerated()), id: \.element.id) { i, f in card(i + 1, f) }
                    }.padding(.horizontal)
                }
                Text(explanations).font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
            }
        }
    }

    private func card(_ n: Int, _ f: FaceReveal) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L.faceTitle(n)).font(.caption.bold())
            if settings.eyeEnlarge > 0 { row(L.cardEye, L.percent(f.eyeChange)) }
            if settings.faceSlim > 0 { row(L.cardFace, L.percent(f.faceChange)) }
            if settings.skinSmooth > 0 { row(L.cardSkin, L.percentPlain(f.skinPercent)) }
            if settings.blush > 0 { row(L.cardBlush, L.percentPlain(f.blushPercent)) }
        }
        .padding(10)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).font(.caption); Spacer(minLength: 12); Text(v).font(.subheadline.bold().monospacedDigit()) }
            .frame(minWidth: 150)
    }

    private var explanations: String {
        var t: [String] = []
        if settings.eyeEnlarge > 0 { t.append(L.explainEye) }
        if settings.faceSlim > 0 { t.append(L.explainSlim) }
        if settings.skinSmooth > 0 { t.append(L.explainSkin) }
        if settings.blush > 0 { t.append(L.explainBlush) }
        return t.joined(separator: "。") + (t.isEmpty ? "" : "。")
    }
}

/// Original landmarks (white, faint) and where the edit moved them (pink).
struct MovedLandmarkOverlay: View {
    let faces: [DetectedFace]
    let moved: [[LandmarkRegion: [CGPoint]]]
    let imageSize: CGSize

    var body: some View {
        Canvas { ctx, size in
            let display = FaceGeometry.displayRect(forImageSize: imageSize, in: size)
            func toView(_ p: CGPoint) -> CGPoint {
                FaceGeometry.displayPoint(fromImagePoint: p, imageSize: imageSize, displayRect: display)
            }
            func draw(_ pts: [CGPoint], closed: Bool, color: Color, dot: CGFloat) {
                let v = pts.map(toView)
                var path = Path(); path.addLines(v)
                if closed { path.closeSubpath() }
                ctx.stroke(path, with: .color(color), lineWidth: 1.2)
                for p in v { ctx.fill(Path(ellipseIn: CGRect(x: p.x - dot / 2, y: p.y - dot / 2, width: dot, height: dot)), with: .color(color)) }
            }
            for (i, face) in faces.enumerated() where i < moved.count {
                for (region, pts) in face.regions where !pts.isEmpty {
                    let orig = pts.map { FaceGeometry.imagePoint(fromLandmark: $0, in: face.boundingBox, imageSize: imageSize) }
                    draw(orig, closed: region.isClosed, color: .white.opacity(0.4), dot: 3)
                    if let m = moved[i][region] { draw(m, closed: region.isClosed, color: .pink, dot: 4) }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

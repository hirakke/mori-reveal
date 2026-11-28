# mori-reveal（MoriKit）

写真やカメラ映像の顔を「盛る」ための Swift ライブラリです。目を大きく、あごを細く、肌をなめらかに、頬に色を足します。さらに、**どこをどれだけ変えたか**をメッシュと数値で見せる「種明かし」機能もあります。

- Apple 標準の Vision と Core Image だけで動きます。外部ライブラリは使っていません。
- 写真にも、撮影中のカメラ映像にも、同じコードで使えます。プリ機風の撮影アプリに組み込めます。
- 加工は部品になっていて、自分の加工を足せます。
- iOS 17 以降、macOS 14 以降。MIT ライセンスです。

*English: MoriKit is a Swift package for face beautification (bigger eyes, slimmer jaw, smoother skin, blush) built only on Vision and Core Image. It works on still photos and live camera frames, lets you add your own effects, and can "reveal" exactly how much each face was changed with a warped mesh and per-face percentages.*

## 目次

1. [できること](#できること)
2. [導入](#導入)
3. [使い方](#使い方)
4. [しくみ](#しくみ)
5. [デモアプリ](#デモアプリ)
6. [フォルダ構成](#フォルダ構成)
7. [ライセンス](#ライセンス)

## できること

| 機能 | 内容 |
|---|---|
| 顔の検出 | Vision で顔と目・口・輪郭などの点（ランドマーク）を取る |
| 盛る | 目・小顔・美肌・チークの4つ。強さは 0〜1 で調整 |
| プリセット | `.natural`（ナチュラル）、`.mori`（盛り）、`.gekimori`（激盛り） |
| 自分の加工を追加 | `FaceEffect` に準拠した型を作って足すだけ |
| 種明かし | 曲がったメッシュ、動いた点、顔ごとの「目 +何%」「顔 −何%」 |
| カメラ向け | カメラの1コマを正しい向きに直す、点のブレを抑える、古いコマを捨てる |
| SwiftUI 部品（任意） | 加工前後の比較、ランドマーク表示、種明かし画面。日本語と英語 |

## 導入

Xcode の **File > Add Package Dependencies…** で次の URL を入力します。

```
https://github.com/hirakke/mori-reveal.git
```

`Package.swift` に書く場合はこうなります。

```swift
dependencies: [
    .package(url: "https://github.com/hirakke/mori-reveal.git", branch: "main")
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "MoriKit", package: "mori-reveal"),    // 加工の本体（UI なし）
        .product(name: "MoriKitUI", package: "mori-reveal"),  // SwiftUI の部品（使うときだけ）
    ])
]
```

## 使い方

### 1. 写真を盛る

```swift
import MoriKit

// 写真を「上向き・原点ゼロ」の画像にそろえる（長辺 2048px まで縮小）
let image = MoriInput.upright(from: cgImage, orientation: .up, maxLongSide: 2048)

// 顔を探す
let faces = try await VisionFaceDetector().detectFaces(in: image)

// 「盛り」プリセットで加工して CGImage にする
let result = MoriRenderer.shared.render(image, recipe: .mori, faces: faces)
```

強さを自分で決めるときは `BeautyRecipe.standard` を使います。

```swift
let recipe = BeautyRecipe.standard(eyeEnlarge: 0.4, faceSlim: 0.3, skinSmooth: 0.5, blush: 0.2)
```

### 2. 撮影アプリに組み込む（カメラ映像）

カメラの1コマ（`CVPixelBuffer`）と、そのコマを上向きにする向きを渡します。インカメラで縦持ちなら、自撮りと同じく左右反転した `.leftMirrored` です。

```swift
import MoriKit
import CoreVideo

actor BoothPipeline {
    private let detector = VisionFaceDetector()
    private var smoother = LandmarkSmoother()   // 点のブレを抑える

    func process(_ buffer: CVPixelBuffer,
                 orientation: CGImagePropertyOrientation,
                 recipe: BeautyRecipe) async -> CGImage? {
        // プレビューは 720px ほどに縮めると軽い
        let image = MoriInput.upright(from: buffer, orientation: orientation, maxLongSide: 720)
        let detected = (try? await detector.detectFaces(in: image)) ?? []
        let faces = smoother.smooth(detected)
        return MoriRenderer.shared.render(image, recipe: recipe, faces: faces)
    }
}
```

カメラは処理より速くコマを送ってきます。`LatestOnlyQueue` を通すと、処理中に来たコマは最新の1つだけが残ります。

```swift
struct CameraFrame: @unchecked Sendable {
    let buffer: CVPixelBuffer
    let orientation: CGImagePropertyOrientation
}

let pipeline = BoothPipeline()
let queue = LatestOnlyQueue<CameraFrame, CGImage?> { frame in
    await pipeline.process(frame.buffer, orientation: frame.orientation, recipe: .mori)
}

// AVCaptureVideoDataOutput のコールバックから
// if let preview = await queue.submit(frame) { ...画面に出す... }
// nil が返ったら、より新しいコマに置き換えられたという意味です
```

シャッターを押したら、撮れた写真を「1. 写真を盛る」と同じ手順で、縮めずに加工します。デモアプリの `CameraSession.swift` と `BoothView.swift` に、カウントダウンつきの撮影画面の実例があります。

### 3. 自分の加工を足す

`FaceEffect` に準拠した型を作ります。`stage` は色を変える加工なら `.color`、形を変える加工なら `.warp` です。色の加工がすべて終わってから、形の加工がかかります。

```swift
import MoriKit
import CoreImage

struct BrightenEffect: FaceEffect {
    var id: String { "brighten" }
    var stage: EffectStage { .color }

    func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
        image.applyingFilter("CIColorControls",
                             parameters: [kCIInputBrightnessKey: 0.08 * strength])
    }
}

let recipe = BeautyRecipe.mori.appending(BrightenEffect(), strength: 0.5)
```

組み込みの加工も、数値を変えて使えます。

```swift
var eyes = EyeEnlargeEffect()
eyes.maxScale = 0.3   // 目の拡大を控えめにする
let mild = BeautyRecipe().appending(eyes, strength: 1.0)
```

### 4. 種明かし（どこをどれだけ変えたか）

```swift
let report = RevealAnalyzer().analyze(recipe: recipe, faces: faces, imageSize: image.extent.size)

for face in report.faces {
    print("目の面積", face.eyeAreaChange)    // 0.6 なら +60%
    print("顔の面積", face.faceAreaChange)   // -0.04 なら -4%
}
// report.mesh は曲がった方眼の画像、report.movedLandmarks は動いた後の点
```

SwiftUI なら `MoriKitUI` の `RevealView` がそのまま使えます。表示の言語は SwiftUI の `locale` に従います。

```swift
RevealView(original: original, edited: edited, faces: faces, recipe: recipe, model: revealModel)
    .environment(\.locale, Locale(identifier: "ja"))
```

### 5. iOS Simulator で試すとき

iOS Simulator では、Vision の顔のランドマークが正しく出ません。

| 状況 | 結果 |
|---|---|
| Simulator・既定の設定 | エラーで止まる |
| Simulator・CPU で処理 | 顔の枠は正しいが、点が顔の中心へ縮む |
| 実機・Mac | 正しい |

そこで `VisionFaceDetector` は、Simulator では顔の枠だけを使い、目や口の位置を枠からの比率で推定します。推定した顔は `isEstimated` が `true` になります。

Simulator でも正確な点を使いたいときは、Mac で点を計算してファイルにしておきます。

```bash
swift run mori-landmarks photo.jpg faces.json
```

```swift
let faces = try [Face].load(from: facesJSONURL)
let detector = PrecomputedFaceDetector(faces: faces)
```

## しくみ

**形の加工は Core Image の `CIBumpDistortion` です。** 目の中心に正の値をかけると広がり、あごの両側に負の値をかけると内側に縮みます。

**美肌は「ぼかした画像を肌の部分だけ重ねる」方法です。** 顔の輪郭を額まで伸ばした形から、目・眉・唇を抜いてマスクにします。そのマスクで、ぼかした画像を元の画像に重ねます。チークは頬の位置に円形のグラデーションを重ねます。

**種明かしは、同じ形の加工を別の画像にかけて測ります。**

- **メッシュ**: 方眼の画像に、写真と同じ形の加工をかけます。
- **動いた点**: 位置を色で表した画像（赤が横、緑が縦）に加工をかけて、各点がどこへ動いたかを読み取ります。
- **何%変わったか**: 目や顔を白く塗った画像に加工をかけ、白い部分の面積を前後で比べます。

この方法なら、自分で足した形の加工も同じように測れます。

**座標の変換は `FaceGeometry` にまとめています。** Vision と Core Image は左下が原点、UIKit と SwiftUI は左上が原点です。変換を一箇所に集めておくと、向きのずれが起きにくくなります。

## デモアプリ

`Examples/MoriDemo.swiftpm` を Xcode で開くと、ライブラリを使ったアプリを動かせます。

- 写真を選んで、スライダーかプリセットで盛ります。
- 「種明かし」に切り替えると、加工前後の比較、メッシュ、数値が出ます。
- インカメラがある端末では「ブース」から、3・2・1 のカウントダウンで撮影できます。

実機で動かすときは、`Examples/MoriDemo.swiftpm/Package.swift` の `teamIdentifier` と `bundleIdentifier` を自分のものに書き換えてください。

写真は同梱していません。自分の写真で試すときは、`Resources/` に `sample_face.jpg` と、`mori-landmarks` で作った `sample_face_landmarks.json` を置きます。この2つは `.gitignore` で除外しているので、誤って公開されません。

## フォルダ構成

| 場所 | 中身 |
|---|---|
| `Sources/MoriKit/` | 加工の本体。UI に依存しない |
| `Sources/MoriKitUI/` | SwiftUI の部品と、日本語・英語の文字列 |
| `Sources/mori-landmarks/` | Mac で顔の点をファイルにするコマンド |
| `Tests/MoriKitTests/` | テスト（`swift test` で実行） |
| `Examples/MoriDemo.swiftpm/` | デモアプリ |

## ライセンス

[MIT License](LICENSE) です。商用を含めて自由に使い、改変し、再配布できます。著作権表示とライセンス文は残してください。

- 外部のライブラリ、フォント、画像、音源は含んでいません。
- 写真は同梱していません。人の写った写真を使うときは、写っている全員の同意を取ってください。
- 「プリクラ」は登録商標です。このプロジェクトは商標の権利者とは関係ありません。

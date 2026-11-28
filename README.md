# mori-reveal

プリ機風の「盛り」加工を、顔のどこをどれだけ変えたかまで見せて種明かしする iOS アプリ（Swift Playgrounds の App Playground）です。

Vision の顔ランドマークと Core Image の標準フィルタだけで顔を加工し、その歪みをメッシュと数値で見える化します。Metal や ARKit は使っていません。このリポジトリは、同じような顔加工アプリを作る人がやり方を応用できるように公開しています。

*English summary: An iOS App Playground that applies purikura-style beauty edits (bigger eyes, slimmer jaw, smoother skin, blush) using only Vision face landmarks and built-in Core Image filters, then reveals exactly what changed with a warped mesh and per-face percentages. It also shows a workaround for Vision face landmarks being wrong in the iOS Simulator.*

## できること

- **盛る**: 目・小顔・美肌・チークの4本のスライダーで加工します。押している間だけ元の写真に戻すボタンがあります。
- **種明かし**: 加工前と加工後を境目のドラッグで見比べます。曲がったメッシュ、動いたランドマーク、顔ごとの「目の大きさ +何%」「顔の幅 −何%」を表示します。

## 動かし方

必要なもの: Xcode 26 以降、または iPad の Swift Playgrounds 4.6 以降。iOS 17 以降。

- **Xcode**: `Purikura.swiftpm` を開いて実行します。
- **実機で動かすとき**: `Purikura.swiftpm/Package.swift` の `teamIdentifier` を自分の Team ID に書き換えてください。`.swiftpm` では Xcode の Signing 画面からチームを選べないためです。
- **iPad**: `Purikura.swiftpm` フォルダを iPad に送り、Swift Playgrounds で開きます。

デモ用の写真は同梱していません。自分の写真を使う手順は「Simulator でランドマークを正しく出す」の節にあります。

## やり方のポイント

### 1. Simulator でランドマークを正しく出す

iOS Simulator では `VNDetectFaceLandmarksRequest` が正しく動きません。iOS 18.5 と 27.0 の Simulator で次のようになりました。

| 設定 | 結果 |
|---|---|
| 既定 | `Could not create inference context`（code 9）で失敗 |
| `usesCPUOnly` などで CPU に固定 | 顔の枠は正しいが、ランドマークが顔の中心へ縮んだ位置に出る |
| 同じ写真を macOS で処理 | 正しい |

そこで、デモ写真のランドマークは Mac で計算して JSON で同梱します。

```bash
swift Tools/precompute_landmarks.swift 写真.jpg Purikura.swiftpm/Resources/sample_face_landmarks.json
cp 写真.jpg Purikura.swiftpm/Resources/sample_face.jpg
```

起動時に `sample_face.jpg` と `sample_face_landmarks.json` が両方あれば、Vision を使わずに JSON を読みます。Simulator で利用者が選んだ写真は、顔の枠だけを使い、目や顎の位置を枠からの比率で推定します（`FaceEstimator.swift`）。実機ではそのまま Vision を使います。

`.gitignore` で `Resources/` の写真と JSON を除外しています。顔写真を公開するには写っている全員の同意が必要なので、誤って公開しないための設定です。

### 2. 座標変換を一箇所にまとめる

Vision の座標は左下原点の正規化値で、ランドマークは顔の枠に対する相対値です。Core Image も左下原点、UIKit と SwiftUI は左上原点です。変換はすべて `FaceGeometry.swift` に集めています。画像は読み込み時に向きを `.up` に焼き込み、長辺を 2048px に縮めてから扱います。

### 3. Core Image の標準フィルタだけで盛る（`BeautyFilter.swift`）

| 加工 | 使うフィルタ | ランドマークの使い方 |
|---|---|---|
| 目を大きく | `CIBumpDistortion`（正のスケール） | 左右の目の中心。半径は目の幅の約1.6倍 |
| 小顔 | `CIBumpDistortion`（負のスケール） | 顎の左右の点を顔の中心へ少し寄せた位置 |
| 美肌 | `CIGaussianBlur` + `CIBlendWithMask` | 顔の輪郭を額まで伸ばしたマスクから、目・眉・唇を抜く |
| チーク | `CIRadialGradient` を重ねる | 目の下の頬の位置 |

色の加工を先に、形の加工（ワープ）を後にかけます。ワープは `applyWarps` という別の関数に分けてあり、これが種明かしの土台になります。

### 4. 種明かしは「同じワープを別の画像にかける」（`RevealAnalysis.swift`）

歪みの式を自分で解かずに、写真にかけたのと同じ `applyWarps` を別の画像にかけて測ります。

- **メッシュ**: 透明な方眼の画像に `applyWarps` をかけて、加工後の写真に重ねます。
- **動いたランドマーク**: 赤が x、緑が y を表すグラデーション画像（座標画像）にワープをかけます。各点の移動先は、この対応を固定点反復で逆にたどって求めます。
- **何%変わったか**: 目や顔の輪郭を白で塗ったマスクにワープをかけます。`CIAreaAverage` で前後の白の面積を比べます。

この方法なら、フィルタを入れ替えても種明かしの側は変えずに済みます。

## ファイル構成

| ファイル | 役割 |
|---|---|
| `FaceDetector.swift` | Vision による検出。Simulator では枠だけ使う |
| `FaceEstimator.swift` | 枠からランドマークを比率で推定 |
| `FaceModels.swift` | 顔データの型と JSON 形式 |
| `FaceGeometry.swift` | 座標変換のすべて |
| `BeautyFilter.swift` / `BeautyRenderer.swift` | 加工と、メインスレッド外での描画 |
| `RevealAnalysis.swift` / `RevealRenderer.swift` / `RevealView.swift` | 種明かしの計算と表示 |
| `Strings.swift` | 画面の文字列（翻訳はこのファイルだけで済む） |
| `Tools/precompute_landmarks.swift` | Mac でランドマークを JSON にするスクリプト |

## ライセンス

コードは [MIT License](LICENSE) です。自由に使い、改変し、再配布できます。著作権表示とライセンス文は残してください。

- 外部のライブラリ、フォント、画像、音源は含んでいません。使っているのは Apple の標準フレームワーク（SwiftUI, Vision, Core Image, PhotosUI）だけです。
- 写真は同梱していません。自分で使う写真は、写っている人全員の同意を取ってください。
- 「プリクラ」は登録商標です。このプロジェクトは商標の権利者とは関係ありません。

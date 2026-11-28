import Foundation

/// Every user-facing string lives here so the UI can be translated in one place.
enum L {
    // Mode
    static let modeEdit = "盛る"
    static let modeReveal = "種明かし"
    static let modePickerLabel = "モード"

    // Photo / toolbar
    static let simulatorMode = "簡易モード（シミュレータ）"
    static let detecting = "検出中…"
    static let noFace = "顔が見つかりません"
    static let pickOrShoot = "写真を選ぶか撮影してください"
    static let pickPhoto = "写真を選ぶ"
    static let shoot = "撮影"
    static let showLandmarks = "ランドマーク表示"
    static let holdOriginal = "元の写真（押している間）"
    static let originalA11y = "元の写真"

    // Sliders
    static let sliderEye = "目"
    static let sliderSlim = "小顔"
    static let sliderSkin = "美肌"
    static let sliderBlush = "チーク"

    // Reveal
    static let before = "加工前"
    static let after = "加工後"
    static let mesh = "メッシュ"
    static let landmarks = "ランドマーク"
    static let rendering = "計算中…"
    static let moveSliders = "スライダーを動かすと、何が変わったかが見えます"
    static let wipeHandleA11y = "加工前後の境目"
    static let cardEye = "目の大きさ"
    static let cardFace = "顔の幅"
    static let cardSkin = "美肌"
    static let cardBlush = "チーク"
    static let cardSkinSub = "スライダー量"
    static func faceTitle(_ n: Int) -> String { "顔 \(n)" }
    static func percent(_ v: Double) -> String { String(format: "%+.0f%%", v * 100) }
    static func percentPlain(_ v: Int) -> String { "\(v)%" }

    static let explainEye = "目のまわりを外側へ押し広げています"
    static let explainSlim = "あごの両側を内側へ引き寄せています"
    static let explainSkin = "肌のこまかい凹凸をぼかしています"
    static let explainBlush = "頬にうすいピンクを重ねています"
}

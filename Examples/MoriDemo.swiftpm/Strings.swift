import Foundation

/// The demo app's own user-facing strings. (MoriKitUI ships its own localized strings.)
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
    static let booth = "ブース"
    static let showLandmarks = "ランドマーク表示"
    static let holdOriginal = "元の写真（押している間）"
    static let originalA11y = "元の写真"

    // Presets
    static let presetNatural = "ナチュラル"
    static let presetMori = "盛り"
    static let presetGekimori = "激盛り"

    // Sliders
    static let sliderEye = "目"
    static let sliderSlim = "小顔"
    static let sliderSkin = "美肌"
    static let sliderBlush = "チーク"

    // Booth
    static let boothTitle = "プリクラブース"
    static let close = "閉じる"
    static let capture = "撮影する"
    static let cameraDenied = "カメラの使用が許可されていません。設定アプリで許可してください。"
    static let cameraUnavailable = "カメラを使えません"
    static let processing = "仕上げています…"
}

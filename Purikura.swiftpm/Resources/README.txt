sample_face.jpg をここに置くと、アプリ起動時のデモ画像として使われます（自分で撮った顔写真を使うこと）。

sample_face_landmarks.json も同じ場所にあると、起動時に Vision を使わず、このJSONの顔ランドマークを使います
（Simulator では Vision のランドマークが不正確なため）。両方そろった時だけ有効です。
JSON は Mac 上で次のコマンドで作ります（Purikura.swiftpm の親フォルダから）:

  swift Tools/precompute_landmarks.swift <元の写真> Purikura.swiftpm/Resources/sample_face_landmarks.json

sample_face.jpg には、同じ写真（EXIFの向きを含む）を使うこと。向きと座標は正規化値なので解像度は違ってよい。

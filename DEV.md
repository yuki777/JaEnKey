# JaEnKey の開発

```sh
make test     # 単体テスト
make install  # ビルドして署名し、/Applications/JaEnKey.app に置いて起動
make release  # 配布用の zip と appcast.xml を作る（Apple の公証を受ける）
make clean    # ビルド生成物を削除
```

`make release` を使うには、あらかじめ次の 2 つを用意しておきます。

- 公証に使う認証情報を、`xcrun notarytool store-credentials notary` で登録しておきます。
- アップデートの署名に使う鍵を、`.build/artifacts/sparkle/Sparkle/bin/generate_keys --account com.yuki777.JaEnKey` で作り、表示された公開鍵を `Support/Info.plist` の `SUPublicEDKey` に入れておきます。

判定ロジック（`TapDetector`）、イベントの読み取り（`EventTap`）、キー送出（`KeySender`）は `Sources/JaEnKeyCore` にあり、単体テストがあります。メニューと権限の処理は `Sources/JaEnKey` にあります。

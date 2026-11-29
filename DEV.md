# JaEnKey の開発

```sh
make test     # 単体テスト
make install  # ビルドして署名し、/Applications/JaEnKey.app に置いて起動
make release  # 配布用の zip と appcast.xml を作る（Apple の公証を受ける）
make clean    # ビルド生成物を削除
```

手元で `make release` を使うには、あらかじめ次の 2 つを用意しておきます。

- 公証に使う認証情報を、`xcrun notarytool store-credentials notary` で登録しておきます。
- アップデートの署名に使う鍵を、`.build/artifacts/sparkle/Sparkle/bin/generate_keys --account com.yuki777.JaEnKey` で作り、表示された公開鍵を `Support/Info.plist` の `SUPublicEDKey` に入れておきます。

## GitHub Actions でリリースする

`v1.2.0` のようなタグを push すると、GitHub Actions（`.github/workflows/release.yml`）が `make release` を実行し、zip と `appcast.xml` を添付したリリースを作ります。

1. `Support/Info.plist` の `CFBundleShortVersionString` と `CFBundleVersion` を上げて、main に入れます。
2. そのコミットにタグを付けて push します。タグは `v` + `CFBundleShortVersionString` にします（一致しないと、ビルドの前に止まります）。

   ```sh
   git tag v1.2.0
   git push origin v1.2.0
   ```

3. 数分でリリースが公開されます。説明文は自動で作られるので、必要なら GitHub の画面で書き換えます。

GitHub の画面で、新しいタグを指定してリリースを作っても動きます。その場合は、作ったリリースにファイルが添付されます。ただし、添付が終わるまでの数分間は、最新のリリースに `appcast.xml` も zip もない状態になり、その間の「アップデートを確認…」は失敗します。

Actions の画面で Release を手動実行（Run workflow）すると、同じ手順でビルドしますが、リリースは作らず、成果物を Artifacts に置くだけにします。Secrets を登録したあとの確認に使えます。

### 必要な Secrets

リポジトリの Settings → Secrets and variables → Actions に、次の 6 つを登録します。`gh` があれば、`gh secret set <名前> < <ファイル>` でも登録できます。

| 名前 | 中身 |
| --- | --- |
| `DEVELOPER_ID_CERT_P12_BASE64` | Developer ID Application 証明書（秘密鍵つき）の .p12 を base64 にしたもの |
| `DEVELOPER_ID_CERT_PASSWORD` | .p12 を書き出すときに付けたパスワード |
| `NOTARY_API_KEY_P8` | App Store Connect の API キー（.p8 ファイルの中身） |
| `NOTARY_API_KEY_ID` | その API キーのキー ID |
| `NOTARY_API_ISSUER_ID` | App Store Connect の Issuer ID |
| `SPARKLE_ED_PRIVATE_KEY` | アップデートの署名に使う秘密鍵（書き出したファイルの中身） |

- 証明書: キーチェーンアクセスの「自分の証明書」で `Developer ID Application: …` を選び、「書き出す」で .p12 にします。パスワードは空にせず、必ず付けます。`base64 -i <書き出した .p12> | pbcopy` でコピーした文字列を登録します。証明書には有効期限があるので、更新したら、この 2 つを登録し直します。
- 公証の API キー: [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api) の「ユーザとアクセス」→「統合」→「App Store Connect API」→「チームキー」で、アクセスを「Developer」にしてキーを作ります。.p8 は一度しかダウンロードできません。キー ID と Issuer ID は同じ画面に出ます。
- アップデートの秘密鍵: 手元のキーチェーンにある鍵を書き出します。新しく作り直すと、公開済みのアプリが更新を受け取れなくなるので、必ず今の鍵を書き出します。登録したら、書き出したファイルは消します。

  ```sh
  .build/artifacts/sparkle/Sparkle/bin/generate_keys --account com.yuki777.JaEnKey -x sparkle-private-key
  pbcopy < sparkle-private-key
  rm sparkle-private-key
  ```

## コードの構成

判定ロジック（`TapDetector`）、イベントの読み取り（`EventTap`）、キー送出（`KeySender`）は `Sources/JaEnKeyCore` にあり、単体テストがあります。メニューと権限の処理は `Sources/JaEnKey` にあります。

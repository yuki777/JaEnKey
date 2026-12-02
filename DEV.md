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

リリースは、[tagpr](https://github.com/Songmu/tagpr) が作る PR をマージするだけです。バージョンを手で上げたり、タグを付けたりする必要はありません。

1. main に変更が入ると、GitHub Actions（`.github/workflows/release.yml`）の tagpr が「Release for v1.2.0」のような PR を作ります。すでにあれば、最新の main に合わせて作り直します。この PR は、`Support/Info.plist` の `CFBundleShortVersionString` と `CFBundleVersion` を上げるだけのものです。
2. リリースしたくなったら、その PR をマージします。すぐにマージする必要はなく、開いたままにしておけば、main が進むたびに更新されます。
3. マージすると、tagpr がタグ（`v1.2.0`）を付け、続けて同じワークフローが単体テストと `make release` を実行して、zip と `appcast.xml` を添付したリリースを公開します。説明文は自動で作られるので、必要なら GitHub の画面で書き換えます。

次のバージョンは、既定では末尾の番号が 1 つ上がります（1.1.0 → 1.1.1）。変えたいときは、次のどちらかにします。

- main にマージする PR に、`minor`（1.1.0 → 1.2.0）か `major`（1.1.0 → 2.0.0）のラベルを付けておきます。tagpr がそれを見て、次のバージョンを決めます。
- すでにできているリリース用の PR のバージョンを変えるときは、その PR のブランチで `Support/Info.plist` の `CFBundleShortVersionString` を直接書き換えます。マージした時点の値がタグになります。

リリース用の PR に `tagpr:minor` や `tagpr:major` のラベルを付けるだけでは、すぐには変わりません。次に main が進んで PR が作り直されるときに反映されます。

tagpr が PR を作れるように、リポジトリの Settings → Actions → General → Workflow permissions で、「Allow GitHub Actions to create and approve pull requests」を有効にしておきます。tagpr の設定は `.tagpr` にあります。

Actions の画面で Release を手動実行（Run workflow）すると、同じ手順でビルドしますが、タグもリリースも作らず、成果物を Artifacts に置くだけにします。Secrets を登録し直したあとの確認に使えます。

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

## 診断ログ

JaEnKey は、macOS の統合ログに診断用の記録を残します。どのキーを押したかは記録しません。

```sh
log show --last 1d --info --predicate 'subsystem == "com.yuki777.JaEnKey"'
```

| 行 | 意味 |
| --- | --- |
| `launched: version=1.1.1 build=5 rollover=ignore listen=true post=true` | 起動した。どの版の、どの設定で動いていたときのログかは、この行で見分ける |
| `rollover setting changed: rollover=switch` | メニューで、下の「敏感モード」を切り替えた |
| `right command tap -> kana` | 単独タップと判定して、かなキーを送った（左は `left command tap -> eisu`） |
| `rollover: command released 24ms after a keyDown and before its keyUp (keyCode=54, held 110ms, rollover=ignore)` | ⌘を押している間にキーが 1 つ押され、そのキーより先に⌘が離された。`keyCode` は⌘の左右（55 が左、54 が右）、`held` は⌘を押していた時間 |
| `no tap: keyDown while command was held (85ms after command down)` | ⌘を押している間に他の入力があり、単独タップではなくなった |
| `command released without a tap (keyCode=54, held 1234ms, reason=held too long)` | 単独タップにも `rollover` にもならずに、⌘が離された。`reason` は下の表のとおり |

タップにならなかった理由（`reason`）は、次のどれかです。

| `reason` | 意味 |
| --- | --- |
| `key` | ⌘を押している間にキーが押された（ふつうの「⌘+キー」） |
| `other input` | クリック、スクロール、音量などの特殊キーがあった |
| `other modifier` | Shift / Control / Option / Fn と一緒に押されていた |
| `held too long` | 他の入力は何もなかったが、1 秒以上押し続けていた |
| `not the candidate` | 反対側の⌘があとから押された、など。判定の対象は、あとから押した側 |

`launched`、タップ、`rollover` の行と、`reason=held too long` の行はディスクに残るので、数日後でも `--last 7d` のようにして読めます。`no tap` などの info レベルの行はメモリにしか残らず、しばらくすると消えます。

### 敏感モード（⌘を押して離す前に次のキーを打った場合の扱い・試験中）

右⌘をタップしてすぐ文字を打つと、⌘を離す前に次のキーの押下が届き、切り替わらないことがあります（[#6](https://github.com/yuki777/JaEnKey/issues/6)）。このとき `rollover` の行が残ります。ショートカットで⌘をキーより先に離したときにも、同じ行が残ります。

既定では、これまでどおり何もしません（`rollover=ignore`）。メニューの「敏感モード: ⌘ を押して離す前に次のキーを打っても切り替える（試験中）」をオンにすると、`rollover` のときにも単独タップと同じように切り替えます（`rollover=switch`、#6 の対応案 2）。選ぶとすぐ反映され、`rollover setting changed: rollover=switch` の行が残ります。設定は `Rollover` という名前で保存されます（`defaults read com.yuki777.JaEnKey Rollover`）。

敏感モードをオン（`switch`）にしても、押したキーが「⌘+キー」として前面のアプリに届くのは変わりません。ショートカットで⌘を先に離したときにも切り替わります。どのくらい起きるかは、`rollover` の行の数と時間から見積もれます。

## コードの構成

判定ロジック（`TapDetector`）、イベントの読み取り（`EventTap`）、キー送出（`KeySender`）は `Sources/JaEnKeyCore` にあり、単体テストがあります。メニューと権限の処理は `Sources/JaEnKey` にあります。

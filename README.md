# JaEnKey

左右の ⌘ キーを単独で押して離すだけで、英語と日本語の入力を切り替える macOS のメニューバーアプリです。機能はこれだけです。

- 左 ⌘ を単独でタップ → 英語（英数キーを押したのと同じ）
- 右 ⌘ を単独でタップ → 日本語（かなキーを押したのと同じ）

US 配列のキーボードで日本語を入力する人向けです。

- ⌘C や ⌘+クリックのように、⌘ を押している間に他のキー・クリック・スクロールがあった場合は何もしません。
- 1 秒以上押し続けてから離した場合も切り替えません。
- 急いで左右を続けて押し、先の ⌘ を離しきる前に次の ⌘ を押した場合は、後から押した側で切り替えます。

## 動作環境

- macOS 14 以降、Apple シリコン搭載の Mac
- 動作を確認しているのは、macOS 27.2、US 配列の内蔵キーボード、ABC と Google 日本語入力の組み合わせです。

## インストール

1. [Releases](https://github.com/yuki777/JaEnKey/releases/latest) から `JaEnKey-<バージョン>.zip` をダウンロードして展開します。
2. `JaEnKey.app` を「アプリケーション」フォルダに移して開きます。

配布している zip のアプリは、Developer ID で署名し、Apple の公証を受けています。

### ソースからビルドする

必要なものは Xcode（Swift 6）です。

```sh
git clone https://github.com/yuki777/JaEnKey.git
cd JaEnKey
make install
```

`make install` は、ビルドして署名し、`/Applications/JaEnKey.app` に置いて起動します。署名には、キーチェーンにある Developer ID Application 証明書を探して使います。証明書がない場合は、簡易署名でビルドできます。

```sh
make install CODESIGN_IDENTITY=-
```

簡易署名では、ビルドし直すたびに macOS が別のアプリとみなすので、下記の許可をやり直すことになります。

## 初回の設定

初回の起動時に、macOS から次の 2 つの許可を求められます。システム設定 > プライバシーとセキュリティ で JaEnKey をオンにしてください。

| 許可 | 何のために使うか | 許可したあと |
|---|---|---|
| 入力監視 | ⌘ キーが押された・離されたことを知るため | JaEnKey を起動し直します |
| アクセシビリティ | 英数キー/かなキーのイベントを送って切り替えるため | そのままで構いません |

許可が足りない間は、メニューバーのキーボード形のアイコンが薄く表示され、メニューに設定を開く項目が出ます。

### ⌃Space を他の用途に使っている場合

tmux の prefix や Emacs のマークなどで ⌃Space を使う場合は、macOS 標準のショートカット「前の入力ソースを選択」（⌃Space）をオフにしてください。システム設定 > キーボード > キーボードショートカット… > 入力ソース にあります。有効のままだと、macOS が ⌃Space を先に受け取って入力を切り替えてしまいます。

## メニュー

メニューバーのキーボード形のアイコンから開きます。先頭にバージョンが表示されます。

- **ログイン時に起動**: オンにすると、ログイン時に自動で起動します。
- **メニューバーに表示**: 選ぶとアイコンを隠します。隠している間も JaEnKey は動き続けます。もう一度表示するには、Spotlight や「アプリケーション」フォルダから JaEnKey をもう一度開きます。
- **JaEnKey を終了**: 終了します。

## 動作とプライバシー

- キーボードとマウスのイベントは見るだけで、止めたり書き換えたりしません。
- どのキーを打ったかは記録しません。ログに出すのは次のものだけです。
  - 起動、権限の状態、タップを検出したこと
  - 調査用（macOS の既定の設定では長く保存されない種類のログです）: ⌘ を押している間に他の入力があったこととその種類、入力ソースが切り替わったこと、修飾キーの変化
- ネットワーク通信をするコードは含まれていません。
- 外部のパッケージは使っていません。macOS と Swift に付属するフレームワークだけで作っています。

切り替わらなかったときは、直後に次のコマンドを実行すると、理由（⌘ を押している間にキー押下があった、など）を確かめられます。

```sh
log show --last 5m --info --predicate 'subsystem == "com.yuki777.JaEnKey" AND process == "JaEnKey"'
```

修飾キーの変化まで見るには、次のコマンドを実行したまま操作します。

```sh
log stream --level debug --predicate 'subsystem == "com.yuki777.JaEnKey" AND process == "JaEnKey"'
```

## 既知の制限

- 他のアプリが ⌘ とキーの組み合わせを先に受け取って消してしまう場合（一部のグローバルホットキー）は、JaEnKey からそのキー押下が見えないため、単独タップと判定して切り替えることがあります。
- ⌘ を離しきる前に次の文字キーを押すと、「⌘+文字」のショートカットとして扱われ、切り替えません。

## 開発

```sh
make test     # 単体テスト
make install  # ビルドして署名し、/Applications/JaEnKey.app に置いて起動
make release  # 配布用の zip を作る（Apple の公証を受ける）
make clean    # ビルド生成物を削除
```

`make release` を使うには、公証に使う認証情報を、あらかじめ `xcrun notarytool store-credentials notary` で登録しておきます。

判定ロジック（`TapDetector`）、イベントの読み取り（`EventTap`）、キー送出（`KeySender`）は `Sources/JaEnKeyCore` にあり、単体テストがあります。メニューと権限の処理は `Sources/JaEnKey` にあります。

## アンインストール

1. メニューで「ログイン時に起動」をオフにし、「JaEnKey を終了」を選びます。
2. `/Applications/JaEnKey.app` をゴミ箱へ移します。
3. システム設定 > プライバシーとセキュリティ の「入力監視」と「アクセシビリティ」から JaEnKey を削除します（`tccutil reset All com.yuki777.JaEnKey` でも消せます）。

## 参考にしたもの

コードは取り込んでいませんが、次のものを参考にしました。

- [⌘英かな](https://github.com/iMasanari/cmd-eikana) と、[Karabiner-Elements](https://karabiner-elements.pqrs.org/) の「コマンドキーを単独で押したときに英数・かなキーを送信する」ルール: 左右 ⌘ の単独タップで切り替えるという発想
- [Eikana.spoon](https://github.com/kouhin/Eikana.spoon): 自分が送ったキーイベントに目印を付けて読み飛ばす方法
- [EisuKana Switch](https://github.com/HaruhikoMotokawa/eisukana-switch): 権限の確認結果がアプリ起動時のまま変わらないことへの対処

## ライセンス

[MIT License](LICENSE)

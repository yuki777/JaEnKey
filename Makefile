APP_NAME := JaEnKey
VERSION := $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)
BUNDLE := build/$(APP_NAME).app
ZIP := build/$(APP_NAME)-$(VERSION).zip
INSTALLED := /Applications/$(APP_NAME).app

# 署名に使う証明書。指定がなければ、キーチェーンにある Developer ID Application 証明書を探して使う。
# 同じ証明書で署名し続けると、ビルドし直しても macOS の権限（入力監視・アクセシビリティ）の許可が残る。
# 証明書がない場合は `make install CODESIGN_IDENTITY=-` で簡易署名にできる（ビルドのたびに許可し直しになる）。
CODESIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $$2; exit}')
# 公証に必要な Hardened Runtime とタイムスタンプは、Developer ID で署名するときだけ付ける。
# タイムスタンプは簡易署名では付けられない。Hardened Runtime を簡易署名に付けると、同梱した
# Sparkle を読み込めず起動に失敗する（同じチームの署名を求められるが、簡易署名にはチームがない）。
CODESIGN_FLAGS := --force $(if $(filter -,$(CODESIGN_IDENTITY)),,--options runtime --timestamp)
SIGN = codesign $(CODESIGN_FLAGS) --sign "$(CODESIGN_IDENTITY)"

# アップデート用のフレームワーク（Sparkle）。アプリの中に同梱する。
SPARKLE_FRAMEWORK := $(BUNDLE)/Contents/Frameworks/Sparkle.framework
# Sparkle に付属するツールの場所と、アップデートの署名に使う鍵のキーチェーン上の名前。
# 鍵は `$(SPARKLE_BIN)/generate_keys --account $(SPARKLE_KEY_ACCOUNT)` で作る。
SPARKLE_BIN := .build/artifacts/sparkle/Sparkle/bin
SPARKLE_KEY_ACCOUNT := com.yuki777.JaEnKey
# アップデートの署名に使う鍵を generate_appcast に渡す引数。手元ではキーチェーンの鍵を使う。
# キーチェーンに鍵がない環境（GitHub Actions）では、書き出した鍵のファイルを
# `SPARKLE_KEY_ARGS="--ed-key-file <ファイル>"` で渡す。
SPARKLE_KEY_ARGS ?= --account $(SPARKLE_KEY_ACCOUNT)
APPCAST := build/appcast.xml
# 公証に出すための zip。公証と検査が通るまで、配布用の名前の zip は作らない。
NOTARY_ZIP := build/$(APP_NAME)-notarize.zip
# appcast に書く zip のダウンロード元。GitHub の Release に添付したファイルの URL になる。
DOWNLOAD_URL_PREFIX := https://github.com/yuki777/JaEnKey/releases/download/v$(VERSION)/

# 公証（notarization）に使う認証情報の登録名。`xcrun notarytool store-credentials notary` で登録する。
NOTARY_PROFILE ?= notary
# 公証の認証情報を notarytool に渡す引数。手元では上の登録名を使う。
# 登録がない環境（GitHub Actions）では、App Store Connect の API キーを
# `NOTARY_ARGS="--key <.p8 ファイル> --key-id <キー ID> --issuer <Issuer ID>"` で渡す。
NOTARY_ARGS ?= --keychain-profile "$(NOTARY_PROFILE)"

.PHONY: test app install release appcast clean

test:
	swift test

app:
	@test -n "$(CODESIGN_IDENTITY)" || { echo "Developer ID Application 証明書が見つかりません。簡易署名でよければ CODESIGN_IDENTITY=- を付けてください"; exit 1; }
	swift build -c release
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Frameworks $(BUNDLE)/Contents/Resources
	cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" $(BUNDLE)/Contents/MacOS/$(APP_NAME)
	cp Support/Info.plist $(BUNDLE)/Contents/Info.plist
	# Sparkle を同梱する。中のシンボリックリンクを保つため、cp ではなく ditto を使う。
	ditto "$$(swift build -c release --show-bin-path)/Sparkle.framework" $(SPARKLE_FRAMEWORK)
	cp .build/checkouts/Sparkle/LICENSE $(BUNDLE)/Contents/Resources/Sparkle-LICENSE.txt
	install_name_tool -add_rpath @executable_path/../Frameworks $(BUNDLE)/Contents/MacOS/$(APP_NAME)
	# Sparkle の部品は、内側から順に 1 つずつ署名する（Sparkle の公式手順。--deep は使わない）。
	$(SIGN) $(SPARKLE_FRAMEWORK)/Versions/B/XPCServices/Installer.xpc
	$(SIGN) --preserve-metadata=entitlements $(SPARKLE_FRAMEWORK)/Versions/B/XPCServices/Downloader.xpc
	$(SIGN) $(SPARKLE_FRAMEWORK)/Versions/B/Autoupdate
	$(SIGN) $(SPARKLE_FRAMEWORK)/Versions/B/Updater.app
	$(SIGN) $(SPARKLE_FRAMEWORK)
	$(SIGN) $(BUNDLE)
	codesign --verify --deep --strict $(BUNDLE)

# 動かすのは /Applications に置いたコピーだけにする（build/ のコピーは起動しない）。
# 古いプロセスが終わりきる前に開くと、二重起動の防止で新しい方が起動しないので、終了を待つ。
install: app
	-pkill -x $(APP_NAME)
	while pgrep -x $(APP_NAME) >/dev/null; do sleep 0.1; done
	rm -rf $(INSTALLED)
	ditto $(BUNDLE) $(INSTALLED)
	open $(INSTALLED)

# 配布用の zip と appcast（アップデートの情報を載せたファイル）を作る。
# 最初に前回の成果物を消す。途中で失敗したときに、古い zip や appcast が配布用の名前で残り、
# 新しいものと取り違えるのを防ぐため。
# app を依存先に書くと、ビルドと署名が削除より先に動き、そこで失敗すると古いものが残る。
# そのため、削除のあとに呼び出す。
# Apple の公証を受け、その結果をアプリに添付（staple）し、検査が通ってから配布用の zip を作る。
release:
	rm -f $(ZIP) $(APPCAST) $(NOTARY_ZIP)
	$(MAKE) app
	ditto -c -k --sequesterRsrc --keepParent $(BUNDLE) $(NOTARY_ZIP)
	xcrun notarytool submit $(NOTARY_ZIP) $(NOTARY_ARGS) --wait
	xcrun stapler staple $(BUNDLE)
	rm $(NOTARY_ZIP)
	spctl --assess --type execute --verbose $(BUNDLE)
	ditto -c -k --sequesterRsrc --keepParent $(BUNDLE) $(ZIP)
	$(MAKE) appcast
	@echo "配布用: $(ZIP) と $(APPCAST)"

# appcast を、配布用の zip（公開するものそのもの）から作り、アップデート用の鍵で署名する。
# 作業フォルダに zip を 1 つだけ入れるのは、appcast に載せるのを最新の 1 版だけにするため。
# アプリに入れた公開鍵と署名に使う鍵が合わないと、generate_appcast は警告を出すだけで、
# 署名のない appcast を作って成功扱いにする。それを公開すると全員の更新が失敗するので、
# 署名が無ければここで止める。
appcast:
	rm -rf build/appcast $(APPCAST)
	mkdir -p build/appcast
	cp $(ZIP) build/appcast/
	$(SPARKLE_BIN)/generate_appcast $(SPARKLE_KEY_ARGS) --download-url-prefix "$(DOWNLOAD_URL_PREFIX)" -o $(APPCAST) build/appcast
	@grep -q 'sparkle:edSignature="' $(APPCAST) || { rm -f $(APPCAST); echo "appcast に署名がありません。Support/Info.plist の SUPublicEDKey と、署名に使った鍵（$(SPARKLE_KEY_ARGS)）が合っているか確かめてください"; exit 1; }

clean:
	rm -rf .build build

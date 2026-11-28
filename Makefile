APP_NAME := JaEnKey
VERSION := $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)
BUNDLE := build/$(APP_NAME).app
ZIP := build/$(APP_NAME)-$(VERSION).zip
INSTALLED := /Applications/$(APP_NAME).app

# 署名に使う証明書。指定がなければ、キーチェーンにある Developer ID Application 証明書を探して使う。
# 同じ証明書で署名し続けると、ビルドし直しても macOS の権限（入力監視・アクセシビリティ）の許可が残る。
# 証明書がない場合は `make install CODESIGN_IDENTITY=-` で簡易署名にできる（ビルドのたびに許可し直しになる）。
CODESIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $$2; exit}')
# 公証に必要なタイムスタンプは、簡易署名では付けられない
CODESIGN_FLAGS := --force --options runtime $(if $(filter -,$(CODESIGN_IDENTITY)),,--timestamp)

# 公証（notarization）に使う認証情報の登録名。`xcrun notarytool store-credentials notary` で登録する。
NOTARY_PROFILE ?= notary

.PHONY: test app install release clean

test:
	swift test

app:
	@test -n "$(CODESIGN_IDENTITY)" || { echo "Developer ID Application 証明書が見つかりません。簡易署名でよければ CODESIGN_IDENTITY=- を付けてください"; exit 1; }
	swift build -c release
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS
	cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" $(BUNDLE)/Contents/MacOS/$(APP_NAME)
	cp Support/Info.plist $(BUNDLE)/Contents/Info.plist
	codesign $(CODESIGN_FLAGS) --sign "$(CODESIGN_IDENTITY)" $(BUNDLE)
	codesign --verify --strict $(BUNDLE)

# 動かすのは /Applications に置いたコピーだけにする（build/ のコピーは起動しない）。
# 古いプロセスが終わりきる前に開くと、二重起動の防止で新しい方が起動しないので、終了を待つ。
install: app
	-pkill -x $(APP_NAME)
	while pgrep -x $(APP_NAME) >/dev/null; do sleep 0.1; done
	rm -rf $(INSTALLED)
	ditto $(BUNDLE) $(INSTALLED)
	open $(INSTALLED)

# 配布用の zip を作る。Apple の公証を受け、その結果をアプリに添付（staple）してから固め直す。
release: app
	ditto -c -k --keepParent $(BUNDLE) $(ZIP)
	xcrun notarytool submit $(ZIP) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(BUNDLE)
	rm $(ZIP)
	ditto -c -k --keepParent $(BUNDLE) $(ZIP)
	spctl --assess --type execute --verbose $(BUNDLE)
	@echo "配布用: $(ZIP)"

clean:
	rm -rf .build build

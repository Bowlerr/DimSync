# Build, test, install and package DimSync. Needs only Xcode.
#
#   make test       run the unit tests
#   make install    build and copy DimSync.app to /Applications
#   make dmg        build a disk image for distribution
#
# Signing defaults to ad-hoc ("sign to run locally"). For a Developer ID build:
#   make dmg SIGN_IDENTITY="Developer ID Application" TEAM_ID=ABCDE12345

PROJECT       := DimSync.xcodeproj
SCHEME        := DimSync
BUNDLE_ID     := io.github.bowlerr.DimSync
BUILD_DIR     ?= build
SIGN_IDENTITY ?= -
TEAM_ID       ?=

VERSION    := $(shell sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' $(PROJECT)/project.pbxproj | head -1)
APP        := $(BUILD_DIR)/Build/Products/Release/DimSync.app
DMG        := $(BUILD_DIR)/DimSync-$(VERSION).dmg
XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(BUILD_DIR)

.PHONY: build test install uninstall dmg clean

build:
	$(XCODEBUILD) -configuration Release build \
		CODE_SIGN_IDENTITY="$(SIGN_IDENTITY)" DEVELOPMENT_TEAM="$(TEAM_ID)" \
		$(if $(TEAM_ID),OTHER_CODE_SIGN_FLAGS=--timestamp)

test:
	$(XCODEBUILD) test

install: build
	-pkill -x DimSync
	rm -rf /Applications/DimSync.app
	ditto "$(APP)" /Applications/DimSync.app
	open /Applications/DimSync.app

# Untick "Launch at Login" in the menu first so macOS forgets the login item.
uninstall:
	-pkill -x DimSync
	rm -rf /Applications/DimSync.app
	-defaults delete $(BUNDLE_ID)

dmg: build
	rm -rf "$(BUILD_DIR)/dmg" "$(DMG)"
	mkdir -p "$(BUILD_DIR)/dmg"
	ditto "$(APP)" "$(BUILD_DIR)/dmg/DimSync.app"
	ln -s /Applications "$(BUILD_DIR)/dmg/Applications"
	hdiutil create -volname DimSync -srcfolder "$(BUILD_DIR)/dmg" -ov -format UDZO "$(DMG)"
	@echo "Created $(DMG)"

clean:
	rm -rf "$(BUILD_DIR)"

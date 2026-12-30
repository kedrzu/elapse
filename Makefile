# Xcode lives outside the active developer dir on this machine, so every
# invocation points DEVELOPER_DIR at it rather than requiring `xcode-select -s`.
export DEVELOPER_DIR := /Applications/Xcode.app/Contents/Developer

XCODEBUILD := $(DEVELOPER_DIR)/usr/bin/xcodebuild
DD         := build/DD
APP_DEBUG  := $(DD)/Build/Products/Debug/Elapse.app
APP_REL    := $(DD)/Build/Products/Release/Elapse.app
INSTALLED  := /Applications/Elapse.app

# The version is the last `vX.Y.Z` tag, never a number kept in the repo. A
# release passes its own (`make build VERSION=1.2.3`); a local build gets the
# last one released, or 0.0.0 before the first tag. Both keys carry it, because
# Sparkle compares CFBundleVersion.
VERSION ?= $(or $(patsubst v%,%,$(shell git describe --tags --abbrev=0 --match 'v*' 2>/dev/null)),0.0.0)
VERSION_FLAGS := MARKETING_VERSION=$(VERSION) CURRENT_PROJECT_VERSION=$(VERSION)

# Extra xcodebuild arguments for `build` and `test`, empty for a local one. The
# release build (scripts/release-build.sh) passes a universal, unsigned build here
# and a derived data path of its own (DD=...), then signs with Developer ID
# itself; CI tests pass CODE_SIGNING_ALLOWED=NO, having no signing identity.
XCODEBUILD_FLAGS ?=

.PHONY: gen build debug test run install uninstall icon icon-concepts icon-palettes dmg-background menubar-preview hud-preview settings-preview history-preview window-preview-tool clean

gen:
	xcodegen generate

build: gen
	$(XCODEBUILD) -scheme Elapse -configuration Release -derivedDataPath $(DD) $(VERSION_FLAGS) $(XCODEBUILD_FLAGS) build

debug: gen
	$(XCODEBUILD) -scheme Elapse -configuration Debug -derivedDataPath $(DD) $(VERSION_FLAGS) build

test: gen
	$(XCODEBUILD) -scheme Elapse -destination 'platform=macOS' -derivedDataPath $(DD) $(XCODEBUILD_FLAGS) test

# ELAPSE_FAST shrinks every threshold by 60x so a full session cycle takes a minute.
run: debug
	-pkill -x Elapse
	ELAPSE_FAST=1 $(APP_DEBUG)/Contents/MacOS/Elapse

install: build
	-pkill -x Elapse
	rm -rf $(INSTALLED)
	cp -R $(APP_REL) $(INSTALLED)
	open $(INSTALLED)

uninstall:
	-pkill -x Elapse
	rm -rf $(INSTALLED)
	@echo "Remove the login item in System Settings > General > Login Items if it lingers."

# The icon tools share Tools/IconKit.swift, so they are compiled rather than run
# through the interpreter: `swift foo.swift` takes a single source file and treats
# anything after it as arguments to the script.
SWIFTC   := xcrun --sdk macosx swiftc
ICON_BIN := build/tools

define build_icon_tool
	@mkdir -p $(ICON_BIN)
	$(SWIFTC) -O Tools/IconKit.swift Tools/Regulator.swift Tools/$(1).swift -o $(ICON_BIN)/$(1)
	./$(ICON_BIN)/$(1)
endef

# Renders the shipping icon into the asset catalog plus SVG layers for Icon Composer.
icon:
	$(call build_icon_tool,RenderAppIcon)

# Renders the sheet of candidate glyph shapes, on one neutral background.
icon-concepts:
	$(call build_icon_tool,RenderIconConcepts)

# Renders the chosen shape across candidate palettes.
icon-palettes:
	$(call build_icon_tool,RenderIconPalettes)

# Draws the picture behind the icons in Elapse.dmg's window, for scripts/dmg.sh.
dmg-background:
	@mkdir -p $(ICON_BIN)
	$(SWIFTC) -O -parse-as-library Tools/IconKit.swift Tools/RenderDMGBackground.swift -o $(ICON_BIN)/RenderDMGBackground
	./$(ICON_BIN)/RenderDMGBackground

# Renders the app's own menu-bar glyphs — the real functions, not copies of them.
menubar-preview:
	@mkdir -p $(ICON_BIN)
	$(SWIFTC) -O Sources/Elapse/UI/MenuBarController.swift Sources/Elapse/HUD/HUDIcons.swift \
		Sources/Elapse/Core/ActivityState.swift Sources/Elapse/HUD/TimeFormatter.swift \
		Tools/RenderMenuBarGlyph.swift -o $(ICON_BIN)/RenderMenuBarGlyph
	./$(ICON_BIN)/RenderMenuBarGlyph

# Renders the app's own pill in every state it has — the real model builder and
# the real view, not a copy of either.
hud-preview:
	@mkdir -p $(ICON_BIN)
	$(SWIFTC) -O Sources/Elapse/Core/ActivityState.swift Sources/Elapse/HUD/TimeFormatter.swift \
		Sources/Elapse/HUD/HUDPalette.swift Sources/Elapse/HUD/HUDFonts.swift \
		Sources/Elapse/HUD/HUDIcons.swift \
		Sources/Elapse/HUD/HUDRenderState.swift \
		Sources/Elapse/HUD/HUDContentView.swift \
		Sources/Elapse/HUD/HUDModel.swift Tools/RenderHUDPreview.swift \
		-o $(ICON_BIN)/RenderHUDPreview
	./$(ICON_BIN)/RenderHUDPreview

# Renders the app's own window — sidebar and page — hosted rather than redrawn,
# the same bargain as hud-preview. Each page at the default size and at the
# minimum width. History runs on a made-up month, never the real log.
WINDOW_SOURCES := \
	Sources/Elapse/Core/ActivityState.swift Sources/Elapse/Core/SessionEvent.swift \
	Sources/Elapse/Core/DayBoundary.swift Sources/Elapse/Core/Seams.swift \
	Sources/Elapse/Core/History.swift \
	Sources/Elapse/HUD/TimeFormatter.swift Sources/Elapse/HUD/HUDPalette.swift \
	Sources/Elapse/HUD/HUDFonts.swift Sources/Elapse/HUD/HUDIcons.swift \
	Sources/Elapse/HUD/HUDPlacement.swift Sources/Elapse/HUD/HUDRenderState.swift \
	Sources/Elapse/HUD/HUDContentView.swift Sources/Elapse/HUD/HUDModel.swift \
	Sources/Elapse/Persistence/StorageLocation.swift Sources/Elapse/Persistence/Settings.swift \
	Sources/Elapse/System/LoginItem.swift Sources/Elapse/System/Updates/UpdateStatus.swift \
	Sources/Elapse/UI/Settings/*.swift Sources/Elapse/UI/Window/*.swift \
	Sources/Elapse/UI/History/*.swift

window-preview-tool:
	@mkdir -p $(ICON_BIN)
	$(SWIFTC) -O -parse-as-library $(WINDOW_SOURCES) Tools/RenderWindowPreview.swift \
		-o $(ICON_BIN)/RenderWindowPreview

# The tools carry no bundle, so their strings are the English source text; the
# locale is pinned to match, or dates would follow the machine's language.
PREVIEW_LOCALE := -AppleLocale en_GB -AppleLanguages '(en)'

settings-preview: window-preview-tool
	./$(ICON_BIN)/RenderWindowPreview settings $(PREVIEW_LOCALE)

history-preview: window-preview-tool
	./$(ICON_BIN)/RenderWindowPreview history $(PREVIEW_LOCALE)

clean:
	rm -rf build Elapse.xcodeproj Tools/out

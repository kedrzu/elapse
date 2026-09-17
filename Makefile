# Xcode lives outside the active developer dir on this machine, so every
# invocation points DEVELOPER_DIR at it rather than requiring `xcode-select -s`.
export DEVELOPER_DIR := /Applications/Xcode.app/Contents/Developer

XCODEBUILD := $(DEVELOPER_DIR)/usr/bin/xcodebuild
DD         := build/DD
APP_DEBUG  := $(DD)/Build/Products/Debug/Elapse.app
APP_REL    := $(DD)/Build/Products/Release/Elapse.app
INSTALLED  := /Applications/Elapse.app

.PHONY: gen build debug test run install uninstall icon icon-concepts clean

gen:
	xcodegen generate

build: gen
	$(XCODEBUILD) -scheme Elapse -configuration Release -derivedDataPath $(DD) build

debug: gen
	$(XCODEBUILD) -scheme Elapse -configuration Debug -derivedDataPath $(DD) build

test: gen
	$(XCODEBUILD) -scheme Elapse -destination 'platform=macOS' -derivedDataPath $(DD) test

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

# Renders the shipping icon into the asset catalog plus SVG layers for Icon Composer.
icon:
	swift Tools/RenderAppIcon.swift

# Renders the exploration sheet of rejected and candidate concepts.
icon-concepts:
	swift Tools/RenderIconConcepts.swift

clean:
	rm -rf build Elapse.xcodeproj Tools/out

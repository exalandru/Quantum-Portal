VERSION := $(shell cat VERSION)
# CFBundleVersion: one integer, the repo's commit count (monotonic on this branch). Override with BUILD=<n>.
BUILD ?= $(shell git rev-list --count HEAD)
# QuantumPrerelease: the test-version marker of this build (`rc.2`), read by the in-app update check. Empty for a final: `make app PRERELEASE=`.
PRERELEASE ?= rc.2
APP := dist/Quantum Portal.app

.PHONY: release help sync test app dmg dmg-background dmg-preview run clean

help:
	@echo "make test   unit tests (guarded: time and memory limit, kills helper processes)"
	@echo "make app    release build -> $(APP) (ad-hoc signed)"
	@echo "make dmg    make app, then package it -> dist/Quantum-Portal-<version>.dmg"
	@echo "make dmg-background  re-render assets/dmg/background*.png (rare; commit the result)"
	@echo "make dmg-preview     composite the real icons onto the background"
	@echo "make run    make app, then open it"
	@echo "make sync   copy releases/apps.json into the PortalCore resources"
	@echo "make clean  remove .build and dist"

# releases/apps.json is the source of truth; PortalCore bundles a byte-identical copy (a test checks it).
sync:
	cp releases/apps.json Sources/PortalCore/Resources/apps.json

test: sync
	TEST_MEM_LIMIT_GB=8 scripts/swift-test-guarded.sh

app: sync
	swift build -c release --product QuantumPortal
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp "$$(swift build -c release --show-bin-path)/QuantumPortal" "$(APP)/Contents/MacOS/QuantumPortal"
	cp -R "$$(swift build -c release --show-bin-path)"/*.bundle "$(APP)/Contents/Resources/"
	cp assets/icons/icon.icns "$(APP)/Contents/Resources/AppIcon.icns"
	test -n "$(BUILD)" || { echo "BUILD is empty (git rev-list --count HEAD failed)" >&2; exit 1; }
	sed -e 's/__VERSION__/$(VERSION)/g' -e 's/__BUILD__/$(BUILD)/g' -e 's/__PRERELEASE__/$(PRERELEASE)/g' Info.plist > "$(APP)/Contents/Info.plist"
	scripts/sign.sh app "$(APP)"
	@echo "Built $(APP) $(VERSION) (build $(BUILD))"

dmg: app
	APPNAME="Quantum Portal.app" scripts/make-dmg.sh

# The disk image's background is committed; packaging needs no Python.
dmg-background:
	uv run --no-project --with numpy --with pillow python scripts/dmg-background.py

dmg-preview:
	uv run --no-project --with pillow python scripts/dmg-preview.py

run: app
	open "$(APP)"

# The only way to build what gets published: the kind of release is explicit (PRERELEASE=rc.N, or PRERELEASE= for a final), the tree is
# committed, and ../QuantumKit sits on the tag of QUANTUMKIT_VERSION (scripts/release-guard.sh). With QUANTUM_SIGN_IDENTITY set to a
# Developer ID, the app and the image are signed with it, notarized and stapled (scripts/sign.sh); a final requires it.
release:
	@scripts/release-guard.sh "$(origin PRERELEASE)"
	QUANTUM_NOTARIZE=$${QUANTUM_SIGN_IDENTITY:+1} $(MAKE) dmg

clean:
	rm -rf .build dist

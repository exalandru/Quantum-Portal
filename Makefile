VERSION := $(shell cat VERSION)
APP := dist/Quantum Portal.app

.PHONY: help sync test app run clean

help:
	@echo "make test   unit tests (guarded: time and memory limit, kills helper processes)"
	@echo "make app    release build -> $(APP) (ad-hoc signed)"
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
	sed 's/__VERSION__/$(VERSION)/g' Info.plist > "$(APP)/Contents/Info.plist"
	codesign --force --deep -s - "$(APP)"
	@echo "Built $(APP) $(VERSION)"

run: app
	open "$(APP)"

clean:
	rm -rf .build dist

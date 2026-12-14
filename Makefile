APP := .build/orbita.app
ICON := .build/orbita.iconset
APPLICATIONS := $(HOME)/Applications

.PHONY: app cask install test check lint format

app: .build/orbita.icns
	swift build -c release --product orbita $(SWIFT_FLAGS)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp Packaging/Info.plist $(APP)/Contents/
	cp .build/orbita.icns $(APP)/Contents/Resources/
	install -m 755 .build/release/orbita $(APP)/Contents/MacOS/
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

# Rasterize the README logo once at Retina resolution, with a macOS icon margin.
.build/orbita.icns: docs/orbita.svg Makefile
	mkdir -p $(ICON)
	sed '1s/0 0 96 96/-12 -12 120 120/; 1s/="96"/="1024"/g' $< > .build/icon.svg
	sips -s format png .build/icon.svg --out .build/icon.png >/dev/null
	@set -e; for size in 16 32 128 256 512; do \
		base=$(ICON)/icon_$${size}x$${size}; \
		sips -Z $$size .build/icon.png --out $$base.png >/dev/null; \
		sips -Z $$((size * 2)) .build/icon.png --out $$base@2x.png >/dev/null; \
	done
	iconutil -c icns $(ICON) -o $@

cask: app
	./scripts/package-cask $(APP)

install: app
	mkdir -p "$(APPLICATIONS)"
	ditto $(APP) "$(APPLICATIONS)/orbita.app"
	codesign --verify --strict "$(APPLICATIONS)/orbita.app"

test:
	./scripts/test

SWIFT_FILES := Package.swift Sources Tests

format:
	swift format --in-place --recursive $(SWIFT_FILES)

lint:
	swift format lint --strict --recursive $(SWIFT_FILES)

check: lint test app

# "0.1.0+1" in pubspec.yaml gives 0.1.0
VERSION := $(shell sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
APK_DIR := build/app/outputs/flutter-apk
APK := $(APK_DIR)/lad-$(VERSION).apk

.PHONY: apk

# Release APK for real phones (32- and 64-bit ARM).
apk:
	flutter build apk --release --target-platform android-arm,android-arm64
	cp $(APK_DIR)/app-release.apk $(APK)
	@echo "APK: $(CURDIR)/$(APK)"

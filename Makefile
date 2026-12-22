.PHONY: apk

# Release APK for real phones (32- and 64-bit ARM).
apk:
	flutter build apk --release --target-platform android-arm,android-arm64
	@echo "APK: $(CURDIR)/build/app/outputs/flutter-apk/app-release.apk"

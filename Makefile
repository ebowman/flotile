.PHONY: build test coverage clean xcodeproj app-build app-test app-test-ci icon release-build dmg notarize release release-dry-run live-ax-test scripts-test status-item-diagnose

build:
	swift build

test:
	swift test

coverage:
	scripts/coverage-gate.sh

scripts-test:
	scripts/test-coverage-gate.sh
	scripts/test-publish-release-notes.sh

clean:
	swift package clean
	rm -rf .build build

xcodeproj:
	xcodegen generate --spec project.yml

app-build: xcodeproj
	xcodebuild -project FloTile.xcodeproj -scheme FloTile -destination 'platform=macOS' \
		-derivedDataPath .build/xcode build CODE_SIGNING_ALLOWED=NO

# SIGNING: uses the project's default automatic signing (team Y5SB82BPYL,
# "Apple Development" identity in the keychain). Verified this works; an ad hoc
# run also passed (append CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual
# DEVELOPMENT_TEAM= for CI machines without the identity). Unsigned
# (CODE_SIGNING_ALLOWED=NO) is NOT sufficient for a hosted test bundle.
app-test: xcodeproj
	xcodebuild test -project FloTile.xcodeproj -scheme FloTile -destination 'platform=macOS' \
		-derivedDataPath .build/xcode

# CI variant of app-test: ad-hoc signed, no certificate or team required.
app-test-ci: xcodeproj
	xcodebuild test -project FloTile.xcodeproj -scheme FloTile -destination 'platform=macOS' \
		-derivedDataPath .build/xcode CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGNING_REQUIRED=NO

icon:
	scripts/generate-icon.sh

release-build:
	scripts/build-app.sh

dmg:
	scripts/make-dmg.sh

notarize:
	scripts/notarize-dmg.sh

# OPERATOR-INVOKED ONLY: creates a real GitHub release. Not a dependency of any
# other target and never run by default or in CI.
release:
	scripts/publish-release.sh

release-dry-run:
	scripts/publish-release.sh --dry-run

# LOCAL ONLY: live Accessibility self-test against TextEdit. Skips (exit 0)
# unless FLOTILE_LIVE_AX_TESTS=1. Not a dependency of any other target; never CI.
live-ax-test:
	scripts/live-ax-test.sh

# LOCAL ONLY: builds the signed Debug app and prints the status-item presence JSON
# line (DEBUG-only --self-test-status-item). Never part of CI.
status-item-diagnose: xcodeproj
	@mkdir -p build
	@xcodebuild -project FloTile.xcodeproj -scheme FloTile -configuration Debug \
		-derivedDataPath .build/xcode build >build/status-item-build.log 2>&1 \
		|| { tail -30 build/status-item-build.log; echo "build failed" >&2; exit 1; }
	@.build/xcode/Build/Products/Debug/FloTile.app/Contents/MacOS/FloTile --self-test-status-item

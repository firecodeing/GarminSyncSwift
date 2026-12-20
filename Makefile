# Development tasks for GarminSyncSwift.
# Run `make` (or `make configure`) to regenerate the Xcode project.
# Run `make check` to run both linters, as the CI lint job does.

SWIFTLINT ?= swiftlint
SWIFTFORMAT ?= swiftformat
SOURCERY ?= sourcery
XCODEBUILD ?= xcodebuild
XCODEPROJ ?= App/GarminSyncIos.xcodeproj
SCHEME ?= GarminSyncIos

.PHONY: configure check lint format lint-fix format-fix build test mocks signing-settings

configure: mocks signing-settings ## Regenerate the Xcode project from App/project.yml
	cd App && xcodegen

signing-settings: ## Render signing.env into the git-ignored App/signing.yml included by App/project.yml
	@if [ -f signing.env ] && grep -qE '^[A-Za-z_][A-Za-z0-9_]*=' signing.env; then \
		{ \
			echo '# Generated from signing.env by `make configure` - do not commit.'; \
			echo 'targets:'; \
			echo '  GarminSyncIos:'; \
			echo '    settings:'; \
			echo '      base:'; \
			sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=\(.*\)/        \1: "\2"/p' signing.env; \
		} > App/signing.yml; \
		echo 'signing-settings: wrote App/signing.yml from signing.env'; \
	else \
		printf '%s\n' '# No signing.env found - no signing settings configured.' '# Copy signing.env.example to signing.env and fill in your values for device builds.' > App/signing.yml; \
		echo 'WARNING: signing.env not found or empty; App/signing.yml has no signing settings. Copy signing.env.example to signing.env for device builds.' >&2; \
	fi

check: lint format ## Run SwiftLint and SwiftFormat checks

lint: ## Run SwiftLint
	$(SWIFTLINT)

format: ## Check SwiftFormat formatting
	$(SWIFTFORMAT) --lint .

lint-fix: ## Apply SwiftLint autocorrections
	$(SWIFTLINT) --fix

format-fix: ## Apply SwiftFormat formatting
	$(SWIFTFORMAT) .

mocks: ## Regenerate Sourcery test doubles for both test targets
	$(SOURCERY)
	$(SOURCERY) --config .sourcery-app.yml

build: configure ## Build the iOS app for the simulator
	$(XCODEBUILD) -project $(XCODEPROJ) -scheme $(SCHEME) \
		-destination 'platform=iOS Simulator,name=iPhone 17' build

test: configure ## Run iOS app unit tests on the simulator
	$(XCODEBUILD) test -project $(XCODEPROJ) -scheme $(SCHEME) \
		-destination 'platform=iOS Simulator,name=iPhone 17'

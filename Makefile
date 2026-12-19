# Development tasks for GarminSyncSwift.
# Run `make` (or `make check`) to run both linters, as the CI lint job does.

SWIFTLINT ?= swiftlint
SWIFTFORMAT ?= swiftformat
XCODEBUILD ?= xcodebuild
XCODEPROJ ?= App/GarminSyncIos.xcodeproj
SCHEME ?= GarminSyncIos

.PHONY: check lint format lint-fix format-fix configure build test

check: lint format ## Run SwiftLint and SwiftFormat checks

lint: ## Run SwiftLint
	$(SWIFTLINT)

format: ## Check SwiftFormat formatting
	$(SWIFTFORMAT) --lint .

lint-fix: ## Apply SwiftLint autocorrections
	$(SWIFTLINT) --fix

format-fix: ## Apply SwiftFormat formatting
	$(SWIFTFORMAT) .

configure: ## Regenerate the Xcode project from App/project.yml
	cd App && xcodegen

build: configure ## Build the iOS app for the simulator
	$(XCODEBUILD) -project $(XCODEPROJ) -scheme $(SCHEME) \
		-destination 'platform=iOS Simulator,name=iPhone 17' build

test: configure ## Run iOS app unit tests on the simulator
	$(XCODEBUILD) test -project $(XCODEPROJ) -scheme $(SCHEME) \
		-destination 'platform=iOS Simulator,name=iPhone 17'

# Development tasks for GarminSyncSwift.
# Run `make` (or `make check`) to run both linters, as the CI lint job does.

SWIFTLINT ?= swiftlint
SWIFTFORMAT ?= swiftformat

.PHONY: check lint format lint-fix format-fix

check: lint format ## Run SwiftLint and SwiftFormat checks

lint: ## Run SwiftLint
	$(SWIFTLINT)

format: ## Check SwiftFormat formatting
	$(SWIFTFORMAT) --lint .

lint-fix: ## Apply SwiftLint autocorrections
	$(SWIFTLINT) --fix

format-fix: ## Apply SwiftFormat formatting
	$(SWIFTFORMAT) .

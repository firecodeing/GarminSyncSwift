# Development tasks for GarminSyncSwift.
# Run `make` (or `make configure`) to regenerate the Xcode project.
# Run `make check` to run both linters, as the CI lint job does.

SWIFTLINT ?= swiftlint
SWIFTFORMAT ?= swiftformat
SOURCERY ?= sourcery

.PHONY: configure check lint format lint-fix format-fix mocks signing-settings

configure: mocks signing-settings ## Regenerate the Xcode project from App/project.yml
	cd App && xcodegen

signing-settings: ## Render signing.env into the git-ignored App/signing.yml included by App/project.yml
	@if [ -f signing.env ] && grep -qE '^[A-Za-z_][A-Za-z0-9_]*=' signing.env; then \
		{ \
			echo '# Generated from signing.env by `make configure` - do not commit.'; \
			echo 'targets:'; \
			for target in GarminSyncIos GarminSyncIosWidget GarminSyncIosTests; do \
				echo "  $$target:"; \
				echo '    settings:'; \
				echo '      base:'; \
				sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=\(.*\)/        \1: "\2"/p' signing.env; \
			done; \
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

mocks: ## Regenerate Sourcery test doubles for the SPM package and each app framework test target
	$(SOURCERY)
	$(SOURCERY) --config .sourcery-domain.yml
	$(SOURCERY) --config .sourcery-data.yml
	$(SOURCERY) --config .sourcery-presentation.yml

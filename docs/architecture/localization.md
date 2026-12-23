# Localization

All user-facing strings in the app must be translatable. This is a hard
requirement — no hardcoded strings in views, view models, or anywhere in
the presentation layer.

**The Domain layer (including `Entities/`) contains no user-facing strings
at all.** Entities are pure data types — no localized strings, no string
literals, no `String(localized:)` calls. If a domain type needs display
text, format it in the Presentation layer instead.

## Rules

- **Use `String(localized:)`** for all user-facing text in SwiftUI views.
  Never use raw string literals for UI text.
- **Use `NSLocalizedString`** for strings needed outside of SwiftUI's
  localization system (e.g., `String(format:)` calls, error messages
  passed to alerts).
- **String Catalog** (`.xcstrings`) is the source of truth for
  translations. Strings are extracted automatically at build time when
  `SWIFT_EMIT_LOC_STRINGS` is enabled (already set in `App/project.yml`).
- **No string concatenation** for localized text. Use `String(format:)`
  with format specifiers instead of building strings by appending
  variables.
- **Pluralization** must use `String(localized:)` with proper plural
  rules (e.g., `"%d file(s)"` should use `.stringsdict` or String
  Catalog plural rules).

## Examples

```swift
// Correct — localized
Text("Sync")
Text(String(localized: "Requesting file list…"))
Text(String(format: NSLocalizedString("%d%% complete", comment: ""), value))

// Wrong — hardcoded
Text("Sync Now")
Text("Requesting file list...")
Text("\(value)% complete")
```

## String Catalog

The app uses Xcode's String Catalog (`.xcstrings`) for managing
translations. The catalog is generated automatically from source code
annotations. To add a new language:

1. Open the `.xcstrings` file in Xcode
2. Add the target language
3. Provide translations for each string

The String Catalog handles pluralization, gender, and other locale-specific
rules automatically.

Building may update `App/GarminSyncIos/Resources/Localizable.xcstrings`
automatically (via `SWIFT_EMIT_LOC_STRINGS` extraction). These updates are
expected and okay — you do not need to revert them. Keep new-string
additions; unrelated extraction churn may be dropped.

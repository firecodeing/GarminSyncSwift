import Foundation

/// `FileManager` subclass declaring `Sendable` conformance.
///
/// Thread-safety invariant: `FileManager` is documented thread-safe by
/// Apple, and this `final` subclass declares the conformance itself. The
/// conformance is `@unchecked` because `FileManager` is annotated
/// non-Sendable-by-assumption in the SDK, so a checked conformance does not
/// compile at the point of use. `FileExportDirectoryStore` additionally
/// serializes every access on its `writeQueue`.
public final class SendableFileManager: FileManager, @unchecked Sendable {}

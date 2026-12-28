// A source-compatible SwiftPM facade: existing clients importing PooToolsDEBUG
// continue to see canonical PTNetworkCapture* types after PR23 extraction.
// Direct source builds compile capture sources into DEBUG and need no re-export.
#if SWIFT_PACKAGE
@_exported import PToolsDebugNetworkCore
#endif

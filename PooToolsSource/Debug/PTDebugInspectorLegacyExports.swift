// Keep existing consumers importing only PooToolsDEBUG source-compatible
// after the 300+ file local Inspector UI source tree becomes its own target.
// SwiftPM owns this bridge; the example host may still compile its local
// Inspector sources, but PTools has no package-manager compatibility branch.
#if SWIFT_PACKAGE
@_exported import PToolsDebugInspectorLegacyUI
#endif

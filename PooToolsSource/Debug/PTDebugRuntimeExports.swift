// Retain the legacy `import PooToolsDEBUG` surface after the instrument
// recorder moved into the standalone Debug Runtime target.
// 中文：Instrument Recorder 拆分到独立 Runtime target 后，继续保留旧的 PooToolsDEBUG 导入方式。
#if SWIFT_PACKAGE
@_exported import PToolsDebugRuntime
#endif

//
//  PTInspectorTaskTypes.swift
//  PToolsDebugInspectorLegacyUI
//
//  Inspector-local callback contracts. These deliberately do not reuse the
//  umbrella PTActionTask/PTBoolTask aliases: the Inspector UI owns the
//  callback lifetime and all call sites are MainActor-bound.
//

public typealias PTInspectorActionTask = @MainActor @Sendable () -> Void
public typealias PTInspectorBoolTask = @MainActor @Sendable (Bool) -> Void

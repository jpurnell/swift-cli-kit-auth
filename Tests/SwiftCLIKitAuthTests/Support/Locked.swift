// Locked.swift
// SwiftCLIKitAuthTests
// Created by Justin Purnell on 2026-12-24.

import Foundation

/// A value only one thread reaches at a time, on every platform the package claims.
///
/// `OSAllocatedUnfairLock` is in the `os` module, which Linux doesn't have, and
/// `Synchronization.Mutex` needs macOS 15, above the package's macOS 14 floor. `NSLock` is in
/// Foundation on both.
// Justification: every read and write of `value` happens inside `withLock`, which holds `lock`, so it is never reached concurrently.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    /// Makes the box.
    /// - Parameter initialState: The value it starts with.
    init(initialState: Value) {
        value = initialState
    }

    /// Runs `body` with the value while holding the lock.
    /// - Parameter body: What to read or change; it must not call back into this box.
    /// - Returns: What `body` returns.
    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

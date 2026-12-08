// UpgradeFixtures.swift
// UpgradeFixtures
// Created by Justin Purnell on 2026-12-08.

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
import Foundation
import SwiftIdentity

/// SplitMix64 (Steele, Lea and Flood, 2014): a seeded generator, so every salt and token a test
/// draws is the same on every run.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    /// A generator whose whole sequence follows from `seed`.
    public init(seed: UInt64) {
        state = seed
    }

    /// The next value of the sequence.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// A private copy of the credential directory SwiftIdentity 0.14.0 wrote (`identity-0.14.0/`,
/// whose README says how), with one more person added by the SwiftIdentity under test.
///
/// - `ada`'s passphrase digest is the 0.14.0 one, under `pbkdf2-sha256-c1`: outdated.
/// - `grace`'s is written here, the way the resolved SwiftIdentity writes one by default: current.
///
/// Every test gets its own copy, so the files in the repository are never written to.
public struct OldDigestDirectory: Sendable {
    /// What can go wrong while the copy is made.
    public enum Failure: Error {
        /// The fixture isn't in the bundle.
        case missingResource
        /// A mode couldn't be set, or the lock couldn't be taken.
        case system
    }

    /// The person whose digest 0.14.0 wrote.
    public static let outdatedSubject = "ada"
    /// The person whose digest is current.
    public static let currentSubject = "grace"
    /// The scheme 0.14.0 wrote under.
    public static let outdatedScheme = "pbkdf2-sha256-c1"
    /// The scheme the resolved SwiftIdentity writes under by default.
    public static let currentScheme = "pbkdf2-sha512-c1"

    /// The copy.
    public let url: URL
    /// The passphrase 0.14.0 generated for `ada`, read from the fixture's `typed.txt`.
    public let outdatedSecret: String
    /// `grace`'s passphrase: words drawn from a seeded generator, so none is written in the source.
    public let currentSecret: String

    /// The copy's path.
    public var path: String { url.path }

    /// What an upgrade of `ada` is marked with.
    public static var mark: PassphraseUpgrade.Mark {
        PassphraseUpgrade.Mark(subjectID: outdatedSubject, from: outdatedScheme, to: currentScheme)
    }

    /// Copies the fixture into a fresh owner-only directory and adds `grace`.
    public init() throws {
        guard let source = Bundle.module.url(forResource: "identity-0.14.0", withExtension: nil) else {
            throw Failure.missingResource
        }
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("upgrade-\(UUID().uuidString)", isDirectory: true).standardized
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard chmod(url.path, 0o700) == 0 else { throw Failure.system }

        var words = SeededGenerator(seed: 0x0D16_E57)
        let currentSecret = (0..<4).map { _ in String(words.next() % 1_000_000_007, radix: 36) }.joined(separator: " ")
        var salts = SeededGenerator(seed: 0x5A17)
        let current = try PassphraseVerifier(
            for: Passphrase(subjectID: Self.currentSubject, secret: currentSecret), using: &salts
        )

        let subjects = try String(contentsOf: source.appendingPathComponent(FileCredentialStore.subjectsFile), encoding: .utf8)
        let verifiers = try String(contentsOf: source.appendingPathComponent(FileCredentialStore.verifiersFile), encoding: .utf8)
        try Self.write(
            subjects + "\(Self.currentSubject) person active\n",
            to: url.appendingPathComponent(FileCredentialStore.subjectsFile)
        )
        try Self.write(
            verifiers + "\(Self.currentSubject) passphrase \(current.encoded) -\n",
            to: url.appendingPathComponent(FileCredentialStore.verifiersFile)
        )

        self.url = url
        self.outdatedSecret = try String(contentsOf: source.appendingPathComponent("typed.txt"), encoding: .utf8)
        self.currentSecret = currentSecret
    }

    /// `ada`'s passphrase, right or wrong.
    public func outdated(wrong: Bool = false) -> Passphrase {
        Passphrase(subjectID: Self.outdatedSubject, secret: outdatedSecret + (wrong ? "x" : ""))
    }

    /// `grace`'s passphrase.
    public func current() -> Passphrase {
        Passphrase(subjectID: Self.currentSubject, secret: currentSecret)
    }

    /// The right passphrase of `subjectID`, whichever of the two it is.
    public func right(for subjectID: String) -> Passphrase {
        subjectID == Self.currentSubject ? current() : outdated()
    }

    /// Which store a test signs in against.
    public enum StoreKind: Sendable {
        /// `FileCredentialStore`: reads its files once, so it never sees its own upgrade.
        case file
        /// `ReloadingCredentialStore`: looks at the files again after an upgrade.
        case reloading
        /// A store that implements nothing about upgrades.
        case unaware
    }

    /// A store over the copy.
    public func store(_ kind: StoreKind, now: @escaping @Sendable () -> Date = { Date() }) throws -> any CredentialStore {
        switch kind {
        case .file: try FileCredentialStore(directory: path, now: now)
        case .reloading: try ReloadingCredentialStore(directory: path, now: now)
        case .unaware: UnawareStore(try FileCredentialStore(directory: path, now: now))
        }
    }

    /// The verifiers file, byte for byte.
    public func verifiers() throws -> Data {
        try Data(contentsOf: url.appendingPathComponent(FileCredentialStore.verifiersFile))
    }

    /// The names in the directory, sorted.
    public func contents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: path).sorted()
    }

    /// The scheme `subject`'s passphrase line is stored under.
    public func storedScheme(of subject: String) throws -> String? {
        let text = String(decoding: try verifiers(), as: UTF8.self)
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 3, fields[0] == subject, fields[1] == "passphrase" else { continue }
            return fields[2].split(separator: "$").first.map(String.init)
        }
        return nil
    }

    /// Takes the directory's lock, as an administrator changing the files would, until
    /// ``HeldLock/release()``.
    public func holdLock() throws -> HeldLock {
        let lock = url.appendingPathComponent(FileCredentialStore.lockFile).path
        let descriptor = open(lock, O_RDWR | O_CREAT, 0o600)
        guard descriptor >= 0, flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw Failure.system }
        return HeldLock(descriptor: descriptor)
    }

    /// Marks the verifiers file read-only, so an upgrade can't be written.
    public func makeVerifiersReadOnly() throws {
        guard chmod(url.appendingPathComponent(FileCredentialStore.verifiersFile).path, 0o400) == 0 else {
            throw Failure.system
        }
    }

    /// Removes the copy.
    public func remove() {
        try? FileManager.default.removeItem(at: url) // silent: best-effort cleanup of the test's own directory
    }

    private static func write(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url)
        guard chmod(url.path, 0o600) == 0 else { throw Failure.system }
    }
}

/// An exclusive lock on a directory's `verifiers.lock`, held until released.
public struct HeldLock: Sendable {
    private let descriptor: Int32

    init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    /// Gives the lock up and closes its file.
    public func release() {
        _ = flock(descriptor, LOCK_UN)
        _ = close(descriptor)
    }
}

/// What an app's `outcomes` closure was told, one entry per call.
public actor UpgradeLog {
    /// Every call's outcomes, in order.
    public private(set) var calls: [[PassphraseUpgrade]] = []

    /// An empty log.
    public init() {}

    /// Records one call.
    public func record(_ upgrades: [PassphraseUpgrade]) {
        calls.append(upgrades)
    }
}

/// A store written before SwiftIdentity 0.16.0: it resolves through another store and implements
/// nothing about upgrades, so the protocol's default answers for it.
public struct UnawareStore: CredentialStore {
    private let base: any CredentialStore

    /// A store that answers as `base` does and knows nothing of upgrades.
    public init(_ base: any CredentialStore) {
        self.base = base
    }

    /// `base`'s answer.
    public func resolve(_ credential: any Credential) async -> Resolution {
        await base.resolve(credential)
    }

    /// `base`'s answer and algorithm.
    public func resolveVerifying(_ credential: any Credential) async -> (Resolution, algorithm: String?) {
        await base.resolveVerifying(credential)
    }
}

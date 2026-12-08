// PassphraseUpgradingSSHTests.swift
// SwiftCLIKitAuthSSHTests
// Created by Justin Purnell on 2026-12-08.

import Testing
import Foundation
import NIOConcurrencyHelpers
import SwiftCLIKit
import SwiftCLIKitSSH
import SwiftIdentity
import SwiftCLIKitAuth
import SwiftCLIKitAuthSSH
import UpgradeFixtures

/// A source that presents fixed credentials, as a prompt answered the same way every time would.
private struct Presenting: CredentialSource {
    let presented: [any Credential]
    var requirements: SourceRequirements { [] }
    func credentials(_ context: SignInContext) async throws -> [any Credential]? { presented }
}

/// Whether a gated app ran.
private final class Ran: Sendable {
    private let box = NIOLockedValueBox(false)
    func mark() { box.withLockedValue { $0 = true } }
    var value: Bool { box.withLockedValue { $0 } }
}

/// The two ways this target presents a passphrase to an `Authenticator`.
enum SSHUpgradePath: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// `ConnectionPassword.verify`: the SSH password, checked during SSH authentication.
    case connectionPassword
    /// `SignInGate`: a source asked inside the session.
    case gate

    var testDescription: String { rawValue }

    static func session(_ identity: SSHClientIdentity?) -> SSHSession {
        SSHSession(
            id: "s", remoteAddress: "127.0.0.1", terminalSize: TerminalSize(columns: 80, rows: 24),
            clientIdentity: identity, verification: nil
        )
    }

    /// Presents `passphrase` once along this path.
    ///
    /// - Parameters:
    ///   - passphrase: The username and password.
    ///   - fixture: The authenticator.
    ///   - upgrading: The app's choice, or nil to name none and so take the default.
    /// - Returns: Whether the connection was admitted (or the gated app ran).
    func present(
        _ passphrase: Passphrase, to fixture: PassphraseStoreFixture, upgrading: PassphraseUpgrading?
    ) async throws -> Bool {
        switch self {
        case .connectionPassword:
            let verifier = if let upgrading {
                ConnectionPassword(authenticator: fixture.authenticator, upgrading: upgrading)
            } else {
                ConnectionPassword(authenticator: fixture.authenticator)
            }
            let attempt = SSHAuthenticationAttempt(
                username: passphrase.subjectID, evidence: .password, password: passphrase.secret
            )
            return await verifier.verify(attempt).admits
        case .gate:
            let roster = try FileCredentialStore(directory: fixture.directory.path)
            let sessions = SessionStore(subjects: { id in roster.subject(id: id) })
            let sources: [any CredentialSource] = [Presenting(presented: [passphrase])]
            let gate = if let upgrading {
                SignInGate(
                    sources: sources, authenticator: fixture.authenticator, admission: .anyone, keys: nil,
                    rememberFor: .seconds(60), sessions: sessions, sessionLifetime: 3600,
                    reresolveEvery: .seconds(300), upgrading: upgrading,
                    generator: { SeededGenerator(seed: 2026) }
                )
            } else {
                SignInGate(
                    sources: sources, authenticator: fixture.authenticator, admission: .anyone, keys: nil,
                    rememberFor: .seconds(60), sessions: sessions, sessionLifetime: 3600,
                    reresolveEvery: .seconds(300), generator: { SeededGenerator(seed: 2026) }
                )
            }
            let ran = Ran()
            let handler = gate.wrap { _, _, _ in ran.mark() }
            try await handler(try SSHBackend(outputHandler: { _ in }), Self.session(nil))
            return ran.value
        }
    }
}

/// The app's choice about upgrading a stored passphrase digest, passed through an SSH
/// connection password and the SSH sign-in gate to a real SwiftIdentity store.
///
/// The outdated digest is one SwiftIdentity 0.14.0 wrote (`Tests/UpgradeFixtures/identity-0.14.0`),
/// not one the code under test produced.
@Suite("PassphraseUpgrading: SSH connection password and sign-in gate")
struct PassphraseUpgradingSSHTests {

    /// The seed every rewriting choice in this suite draws its salt from.
    static let saltSeed: UInt64 = 0x5A5A

    static func rewriting(_ log: UpgradeLog) -> PassphraseUpgrading {
        .rewrite(generator: { SeededGenerator(seed: saltSeed) }, outcomes: { await log.record($0) })
    }

    static func reporting(_ log: UpgradeLog) -> PassphraseUpgrading {
        .report(outcomes: { await log.record($0) })
    }

    @Test("By default nothing is asked: the connection is admitted and the directory is byte for byte as it was",
          arguments: SSHUpgradePath.allCases)
    func defaultAsksNothing(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: nil))
        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: .never))

        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("Report: an outdated digest is needed, a current one is notNeeded, and nothing is written",
          arguments: SSHUpgradePath.allCases)
    func reportWritesNothing(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.reporting(log)))
        #expect(try await path.present(directory.current(), to: fixture, upgrading: Self.reporting(log)))

        #expect(await log.calls == [[.needed(OldDigestDirectory.mark)], [.notNeeded]])
        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("Rewrite: a correct password upgrades the digest with the app's salt, and the next connection is notNeeded",
          arguments: SSHUpgradePath.allCases)
    func rewriteUpgrades(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let before = String(decoding: try directory.verifiers(), as: UTF8.self)
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log)))
        #expect(await log.calls == [[.upgraded(OldDigestDirectory.mark)]])

        var sameSeed = SeededGenerator(seed: Self.saltSeed)
        let expected = try PassphraseVerifier(for: directory.outdated(), using: &sameSeed)
        let outdatedLine = try #require(before.split(whereSeparator: \.isNewline).first { $0.hasPrefix("ada passphrase ") })
        let after = String(decoding: try directory.verifiers(), as: UTF8.self)
        #expect(after == before.replacingOccurrences(of: outdatedLine, with: "ada passphrase \(expected.encoded) -"))
        #expect(try directory.contents() == ["subjects", "verifiers", "verifiers.lock"])

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log)))
        #expect(await log.calls == [[.upgraded(OldDigestDirectory.mark)], [.notNeeded]])
        #expect(String(decoding: try directory.verifiers(), as: UTF8.self) == after)
    }

    @Test("A wrong password reports nothing and changes nothing, whatever the choice",
          arguments: SSHUpgradePath.allCases)
    func wrongPassword(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        let choices: [PassphraseUpgrading?] = [nil, .never, Self.reporting(log), Self.rewriting(log)]
        for choice in choices {
            let admitted = try await path.present(directory.outdated(wrong: true), to: fixture, upgrading: choice)
            #expect(!admitted)
        }

        #expect(await log.calls.isEmpty)
        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("A store that implements none of it answers unsupported, and the connection is admitted",
          arguments: SSHUpgradePath.allCases)
    func unsupportedStore(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .unaware)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.reporting(log)))
        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log)))

        #expect(await log.calls == [[.unsupported], [.unsupported]])
        #expect(try directory.verifiers() == before)
    }

    @Test("A held lock is never waited for: the answer is busy, the connection is admitted, a later one upgrades",
          arguments: SSHUpgradePath.allCases)
    func busyStore(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        // The lock stays held until after the verdict, so a verifier that waited for it would
        // never return here.
        let held = try directory.holdLock()
        let admitted = try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log))
        let whileHeld = try directory.verifiers()
        held.release()

        #expect(admitted)
        #expect(await log.calls == [[.busy(OldDigestDirectory.mark)]])
        #expect(whileHeld == before)

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log)))
        #expect(await log.calls.last == [.upgraded(OldDigestDirectory.mark)])
    }

    @Test("An upgrade that can't be written reaches the app as failed, and the connection is admitted",
          arguments: SSHUpgradePath.allCases)
    func failedUpgrade(path: SSHUpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .file)
        let before = try directory.verifiers()
        try directory.makeVerifiersReadOnly()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, upgrading: Self.rewriting(log)))

        #expect(await log.calls == [[.failed(OldDigestDirectory.mark, .readOnly)]])
        #expect(try directory.verifiers() == before)
    }

    @Test("A connection password the app then refuses was still verified, so its outcome is still reported")
    func outcomesPrecedeAdmission() async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try PassphraseStoreFixture(over: directory, store: .reloading)
        let log = UpgradeLog()
        let verifier = ConnectionPassword(
            authenticator: fixture.authenticator, admission: .subjects(["grace"]), upgrading: Self.reporting(log)
        )

        let verdict = await verifier.verify(SSHAuthenticationAttempt(
            username: "ada", evidence: .password, password: directory.outdatedSecret
        ))

        #expect(!verdict.admits)
        #expect(await log.calls == [[.needed(OldDigestDirectory.mark)]])
    }

    @Test("A remembered SSH key is no passphrase: SSHKeyStore answers unsupported and the key still signs in")
    func rememberedKeyIsUnsupported() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("upgrade-keys-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        defer { try? FileManager.default.removeItem(at: url) } // silent: best-effort cleanup of the test's own directory
        let instant = Date(timeIntervalSince1970: 1_800_000_000)
        let ada = Subject(id: "ada", kind: .person, attributes: [:])
        let roster: @Sendable (String) async -> Subject? = { $0 == "ada" ? ada : nil }
        let keys = try SSHKeyStore(url: url.appendingPathComponent("ssh-keys"), subjects: roster, now: { instant })
        let key = try #require(SSHPublicKeyCredential(openSSH: try SSHPublicKeyCredentialTests.fixture("user_ed25519.pub")))
        try await keys.bind(key, to: "ada", until: instant.addingTimeInterval(3600))
        let log = UpgradeLog()
        let gate = SignInGate(
            sources: [ConnectionKey()],
            authenticator: Authenticator(stores: [keys], audit: nil, now: { instant }),
            admission: .anyone, keys: keys, rememberFor: .seconds(60),
            sessions: SessionStore(subjects: roster, now: { instant }), sessionLifetime: 3600,
            reresolveEvery: .seconds(300), now: { instant }, upgrading: Self.rewriting(log),
            generator: { SeededGenerator(seed: 2026) }
        )
        let ran = Ran()

        let handler = gate.wrap { _, _, _ in ran.mark() }
        try await handler(
            try SSHBackend(outputHandler: { _ in }),
            SSHUpgradePath.session(SSHClientIdentity(username: "ada", evidence: .publicKey(openSSH: key.openSSH)))
        )

        #expect(ran.value)
        #expect(await log.calls == [[.unsupported]])
    }
}

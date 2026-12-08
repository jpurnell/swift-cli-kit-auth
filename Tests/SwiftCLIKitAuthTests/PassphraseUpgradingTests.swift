// PassphraseUpgradingTests.swift
// SwiftCLIKitAuthTests
// Created by Justin Purnell on 2026-12-08.

import Testing
import Foundation
import SwiftIdentity
import SwiftCLIKitAuth
import UpgradeFixtures

/// The two ways this target presents credentials to an `Authenticator`.
enum UpgradePath: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// `CLISignIn.signIn`.
    case commandLine
    /// `AccessLease.reverify`, through a ``StepUp``.
    case stepUp

    var testDescription: String { rawValue }

    /// Presents `passphrase` once along this path.
    ///
    /// - Parameters:
    ///   - passphrase: What the person typed.
    ///   - fixture: The authenticator and sessions.
    ///   - directory: Where the right passphrases are, for the lease a step-up needs first.
    ///   - upgrading: The app's choice, or nil to name none and so take the default.
    ///   - admission: The app's admission rule, on the command-line path.
    /// - Returns: Whether the person was signed in (or re-verified).
    func present(
        _ passphrase: Passphrase, to fixture: IdentityFixture, in directory: OldDigestDirectory,
        upgrading: PassphraseUpgrading?, admission: Admission = .anyone
    ) async throws -> Bool {
        var generator = SeededGenerator(seed: 7)
        let source = FixedSource(credentials: [passphrase])
        let now: @Sendable () -> Date = { fixture.date.instant }
        switch self {
        case .commandLine:
            do {
                let lease: AccessLease
                if let upgrading {
                    lease = try await CLISignIn.signIn(
                        sources: [source], authenticator: fixture.authenticator, admission: admission,
                        presenter: RecordingPresenter(), sessions: fixture.sessions, lifetime: 3600,
                        reresolveEvery: .seconds(300), now: now, upgrading: upgrading, generator: &generator
                    )
                } else {
                    lease = try await CLISignIn.signIn(
                        sources: [source], authenticator: fixture.authenticator, admission: admission,
                        presenter: RecordingPresenter(), sessions: fixture.sessions, lifetime: 3600,
                        reresolveEvery: .seconds(300), now: now, generator: &generator
                    )
                }
                await lease.end()
                return true
            } catch SignInError.failed {
                return false
            }
        case .stepUp:
            // The lease's own sign-in goes round this package, so it asks nothing about upgrades.
            let admitted = try await fixture.authenticate([directory.right(for: passphrase.subjectID)])
            let presenter = RecordingPresenter()
            let stepUp = if let upgrading {
                StepUp(sources: [source], authenticator: fixture.authenticator, presenter: presenter, upgrading: upgrading)
            } else {
                StepUp(sources: [source], authenticator: fixture.authenticator, presenter: presenter)
            }
            let lease = await AccessLease(
                authentication: admitted, sessions: fixture.sessions, lifetime: 3600,
                reresolveEvery: .seconds(300), stepUp: stepUp, now: now, generator: &generator
            )
            do {
                _ = try await lease.reverify(minimum: .singleFactor, maximumAge: .zero)
                await lease.end()
                return true
            } catch SignInError.failed {
                await lease.end()
                return false
            }
        }
    }
}

/// The app's choice about upgrading a stored passphrase digest, passed through a command-line
/// sign-in and a lease's step-up to a real SwiftIdentity store.
///
/// The outdated digest is one SwiftIdentity 0.14.0 wrote (`Tests/UpgradeFixtures/identity-0.14.0`),
/// not one the code under test produced.
@Suite("PassphraseUpgrading: command-line sign-in and step-up")
struct PassphraseUpgradingTests {

    /// The seed every rewriting choice in this suite draws its salt from.
    static let saltSeed: UInt64 = 0xA5A5

    static func rewriting(_ log: UpgradeLog) -> PassphraseUpgrading {
        .rewrite(generator: { SeededGenerator(seed: saltSeed) }, outcomes: { await log.record($0) })
    }

    static func reporting(_ log: UpgradeLog) -> PassphraseUpgrading {
        .report(outcomes: { await log.record($0) })
    }

    @Test("By default nothing is asked: the sign-in succeeds and the directory is byte for byte as it was",
          arguments: UpgradePath.allCases)
    func defaultAsksNothing(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: nil))
        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: .never))

        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("Report: an outdated digest is needed, a current one is notNeeded, and nothing is written",
          arguments: UpgradePath.allCases)
    func reportWritesNothing(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.reporting(log)))
        #expect(try await path.present(directory.current(), to: fixture, in: directory, upgrading: Self.reporting(log)))

        #expect(await log.calls == [[.needed(OldDigestDirectory.mark)], [.notNeeded]])
        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("Rewrite: a correct passphrase upgrades the digest with the app's salt, and the next sign-in is notNeeded",
          arguments: UpgradePath.allCases)
    func rewriteUpgrades(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let before = String(decoding: try directory.verifiers(), as: UTF8.self)
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log)))
        #expect(await log.calls == [[.upgraded(OldDigestDirectory.mark)]])

        // The line written is the one SwiftIdentity derives from the app's generator: no other
        // source of randomness was used. Every other byte of the file is as it was.
        var sameSeed = SeededGenerator(seed: Self.saltSeed)
        let expected = try PassphraseVerifier(for: directory.outdated(), using: &sameSeed)
        let outdatedLine = try #require(before.split(whereSeparator: \.isNewline).first { $0.hasPrefix("ada passphrase ") })
        let after = String(decoding: try directory.verifiers(), as: UTF8.self)
        #expect(after == before.replacingOccurrences(of: outdatedLine, with: "ada passphrase \(expected.encoded) -"))
        #expect(try directory.storedScheme(of: "ada") == OldDigestDirectory.currentScheme)
        #expect(try directory.contents() == ["subjects", "verifiers", "verifiers.lock"])

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log)))
        #expect(await log.calls == [[.upgraded(OldDigestDirectory.mark)], [.notNeeded]])
        #expect(String(decoding: try directory.verifiers(), as: UTF8.self) == after)
    }

    @Test("A wrong passphrase reports nothing and changes nothing, whatever the choice",
          arguments: UpgradePath.allCases)
    func wrongPassphrase(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        let choices: [PassphraseUpgrading?] = [nil, .never, Self.reporting(log), Self.rewriting(log)]
        for choice in choices {
            let signedIn = try await path.present(directory.outdated(wrong: true), to: fixture, in: directory, upgrading: choice)
            #expect(!signedIn)
        }

        #expect(await log.calls.isEmpty)
        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("A store that implements none of it answers unsupported, and the sign-in succeeds",
          arguments: UpgradePath.allCases)
    func unsupportedStore(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .unaware)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.reporting(log)))
        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log)))

        #expect(await log.calls == [[.unsupported], [.unsupported]])
        #expect(try directory.verifiers() == before)
        #expect(try directory.contents() == ["subjects", "verifiers"])
    }

    @Test("A store whose lock is held answers busy without waiting; the sign-in succeeds and a later one upgrades",
          arguments: UpgradePath.allCases)
    func busyStore(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let before = try directory.verifiers()
        let log = UpgradeLog()

        let held = try directory.holdLock()
        let signedIn = try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log))
        let whileHeld = try directory.verifiers()
        held.release()

        #expect(signedIn)
        #expect(await log.calls == [[.busy(OldDigestDirectory.mark)]])
        #expect(whileHeld == before)

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log)))
        #expect(await log.calls.last == [.upgraded(OldDigestDirectory.mark)])
    }

    @Test("An upgrade that can't be written reaches the app as failed, and the sign-in succeeds",
          arguments: UpgradePath.allCases)
    func failedUpgrade(path: UpgradePath) async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .file)
        let before = try directory.verifiers()
        try directory.makeVerifiersReadOnly()
        let log = UpgradeLog()

        #expect(try await path.present(directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log)))

        #expect(await log.calls == [[.failed(OldDigestDirectory.mark, .readOnly)]])
        #expect(try directory.verifiers() == before)
    }

    @Test("The app hears about an upgrade before admission: a person the app then refuses was still upgraded")
    func outcomesPrecedeAdmission() async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let log = UpgradeLog()

        let signedIn = try await UpgradePath.commandLine.present(
            directory.outdated(), to: fixture, in: directory, upgrading: Self.rewriting(log),
            admission: .subjects(["grace"])
        )

        #expect(!signedIn)
        #expect(await log.calls == [[.upgraded(OldDigestDirectory.mark)]])
        #expect(try directory.storedScheme(of: "ada") == OldDigestDirectory.currentScheme)
    }

    @Test("A command-line sign-in hands its choice to the lease, so a step-up reports too")
    func signInChoiceReachesStepUp() async throws {
        let directory = try OldDigestDirectory()
        defer { directory.remove() }
        let fixture = try IdentityFixture(over: directory, store: .reloading)
        let log = UpgradeLog()
        var generator = SeededGenerator(seed: 7)

        let lease = try await CLISignIn.signIn(
            sources: [FixedSource(credentials: [directory.outdated()])], authenticator: fixture.authenticator,
            admission: .anyone, presenter: RecordingPresenter(), sessions: fixture.sessions, lifetime: 3600,
            reresolveEvery: .seconds(300), now: { fixture.date.instant }, upgrading: Self.reporting(log),
            generator: &generator
        )
        _ = try await lease.reverify(minimum: .singleFactor, maximumAge: .zero)
        await lease.end()

        #expect(await log.calls == [[.needed(OldDigestDirectory.mark)], [.needed(OldDigestDirectory.mark)]])
    }

    @Test("Each credential presented together gets its own outcome, in order")
    func oneOutcomePerCredential() async throws {
        let log = UpgradeLog()
        let upgrading = Self.reporting(log)
        var generator = SeededGenerator(seed: 7)
        let sessions = SessionStore(subjects: { $0 == "ada" ? Fixture.ada : nil }, now: { Fixture.instant })

        let lease = try await CLISignIn.signIn(
            sources: [FixedSource(credentials: [Passphrase(subjectID: "ada", secret: "right"), BearerKey("ada-key")])],
            authenticator: Fixture.authenticator, admission: .anyone, presenter: RecordingPresenter(),
            sessions: sessions, lifetime: 3600, reresolveEvery: .seconds(300), now: { Fixture.instant },
            upgrading: upgrading, generator: &generator
        )
        await lease.end()

        #expect(await log.calls == [[.unsupported, .unsupported]])
    }
}

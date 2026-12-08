// PassphraseUpgrading.swift
// SwiftCLIKitAuth
// Created by Justin Purnell on 2026-12-08.

import SwiftIdentity

/// The app's choice about upgrading a stored passphrase digest when its owner signs in.
///
/// SwiftIdentity 0.16.0 can say, at a sign-in, whether the digest it verified a passphrase
/// against is one the deployment no longer writes, and can replace it with a current one. This
/// package doesn't own the credential store, so it doesn't choose: the app picks one of three, and
/// every sign-in this package runs passes that choice to the app's `Authenticator` and hands what
/// came back to the app.
///
/// - ``never``: don't ask. **The default everywhere**, and exactly what happened before this type
///   existed: nothing is reported, nothing is written, and nothing is called.
/// - ``report(outcomes:)``: ask each store whether the digest needs upgrading. Nothing is written.
/// - ``rewrite(generator:parameters:outcomes:)``: also replace an outdated digest, after every
///   credential presented has verified and never otherwise.
///
/// Pass the same value wherever the app signs people in: `CLISignIn.signIn(…upgrading:…)`,
/// ``StepUp``, and in SwiftCLIKitAuthSSH `SignInGate` and `ConnectionPassword`.
///
/// ```swift
/// import SwiftCLIKitAuth
/// import SwiftIdentity
///
/// func upgrading(log: @escaping @Sendable (String) -> Void) -> PassphraseUpgrading {
///     .rewrite(generator: { SystemRandomNumberGenerator() }) { upgrades in
///         for upgrade in upgrades {
///             switch upgrade {
///             case .upgraded(let mark): log("\(mark.subjectID): \(mark.from) is now \(mark.to)")
///             case .failed(let mark, let reason): log("\(mark.subjectID) stays on \(mark.from): \(reason)")
///             case .busy(let mark): log("\(mark.subjectID): store busy, a later sign-in upgrades")
///             default: break
///             }
///         }
///     }
/// }
/// ```
///
/// ## Before choosing a rewrite
///
/// **Every reader and every administration tool of the store's verifiers file must be on
/// SwiftIdentity 0.16.0 or later before any process asks for a rewrite.** An upgraded digest is
/// under the scheme the deployment writes, which a reader before 0.15.0 refuses together with the
/// whole file; and a rewrite makes the signing-in process a second writer of that file, which only
/// 0.16.0's administration takes a lock against. Read SwiftIdentity's `PassphraseUpgradeMode`
/// before turning it on.
///
/// A rewrite also means:
/// - a `verifiers.lock` file appears beside the verifiers file. It is empty and owner-only;
///   leave it there.
/// - the upgraded person's failed-attempt count restarts once, because the count is kept under a
///   key derived from the digest's salt and the new digest has a new salt.
/// - going back to a build on SwiftIdentity before 0.15.0 means reissuing every upgraded
///   passphrase. Choosing ``never`` or ``report(outcomes:)`` again stops further upgrades and
///   undoes none.
///
/// ## What the app is told
///
/// `outcomes` is called once for each set of credentials that authenticated, with one
/// SwiftIdentity `PassphraseUpgrade` per credential in the order presented: `notNeeded`, `needed`,
/// `upgraded`, `superseded`, `busy`, `failed`, or `unsupported` from a store that neither reports
/// nor upgrades. It is not called for credentials that were refused, so a wrong passphrase reports
/// nothing, and it is called before the app's admission rule is asked: an upgrade follows proof of
/// the passphrase, not admission.
///
/// Everything in an outcome may be logged. It names a subject and two scheme identifiers and
/// never a passphrase, a salt or a digest.
///
/// **No outcome changes a sign-in.** A digest that couldn't be upgraded, a busy store and a store
/// that doesn't support any of this all sign the person in exactly as ``never`` would. The call is
/// awaited before the sign-in goes on, so keep it short: write a log line, don't wait on anything.
///
/// ## What a rewrite costs
///
/// One mode is made per authentication attempt, so `generator` is called once per attempt and a
/// salt is drawn whether or not the attempt succeeds. A sign-in that upgrades verifies the
/// passphrase a second time and derives the replacement, once per person. The store's lock is
/// tried once and never waited for.
public struct PassphraseUpgrading: Sendable {
    /// The three choices.
    private enum Choice: Sendable {
        case never
        case report
        case rewrite(generator: @Sendable () -> any RandomNumberGenerator & Sendable, parameters: String?)
    }

    private let choice: Choice
    private let outcomes: @Sendable ([PassphraseUpgrade]) async -> Void

    private init(_ choice: Choice, outcomes: @escaping @Sendable ([PassphraseUpgrade]) async -> Void) {
        self.choice = choice
        self.outcomes = outcomes
    }

    /// Don't ask: nothing is reported and nothing is written. The default.
    public static let never = PassphraseUpgrading(.never, outcomes: { _ in })

    /// Ask whether each stored digest needs upgrading, and write nothing.
    ///
    /// For a process that must not, or cannot, write the credential store, and for finding out how
    /// many digests are outdated before choosing a rewrite.
    ///
    /// - Parameter outcomes: Told what each store answered, once per successful authentication.
    /// - Returns: The choice.
    public static func report(
        outcomes: @escaping @Sendable ([PassphraseUpgrade]) async -> Void
    ) -> PassphraseUpgrading {
        PassphraseUpgrading(.report, outcomes: outcomes)
    }

    /// Replace an outdated digest once its owner has signed in.
    ///
    /// - Parameters:
    ///   - generator: Makes the randomness a replacement digest's salt is drawn from, such as
    ///     `{ SystemRandomNumberGenerator() }`. Called once per authentication attempt. No
    ///     default, as nowhere in this package has one: the choice is made where it can be seen.
    ///   - parameters: The cost to write with, in the writing scheme's own format, or `nil` for
    ///     the scheme's default.
    ///   - outcomes: Told what was found or done, once per successful authentication.
    /// - Returns: The choice.
    public static func rewrite(
        generator: @escaping @Sendable () -> any RandomNumberGenerator & Sendable,
        parameters: String? = nil,
        outcomes: @escaping @Sendable ([PassphraseUpgrade]) async -> Void
    ) -> PassphraseUpgrading {
        PassphraseUpgrading(.rewrite(generator: generator, parameters: parameters), outcomes: outcomes)
    }

    /// Who `credentials` prove, or nothing: the one place this package asks an `Authenticator`.
    ///
    /// With ``never`` this is `Authenticator.authentication(for:)` and nothing else. Otherwise
    /// the authenticator is asked with the app's mode, the reason for a refusal is dropped here,
    /// and the outcomes of a successful authentication go to the app.
    ///
    /// - Parameters:
    ///   - credentials: Everything presented.
    ///   - authenticator: The app's authenticator.
    /// - Returns: The authentication, or `nil`.
    package func authentication(
        for credentials: [any Credential], by authenticator: Authenticator
    ) async -> Authentication? {
        let mode: PassphraseUpgradeMode
        switch choice {
        case .never:
            return await authenticator.authentication(for: credentials)
        case .report:
            mode = .report
        case .rewrite(let makeGenerator, let parameters):
            var generator = makeGenerator()
            mode = Self.rewriting(using: &generator, parameters: parameters)
        }
        let (resolution, upgrades) = await authenticator.authenticate(credentials, upgrading: mode)
        guard case .authenticated(let authentication) = resolution else { return nil }
        await outcomes(upgrades)
        return authentication
    }

    /// A rewriting mode whose salt is drawn from `generator`.
    private static func rewriting<Generator: RandomNumberGenerator>(
        using generator: inout Generator, parameters: String?
    ) -> PassphraseUpgradeMode {
        .rewrite(using: &generator, parameters: parameters)
    }
}

# Changelog

All notable changes to swift-cli-kit-auth will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- swift-identity resolved at 1.4.0 (from 1.0.0). No code change.

## [1.0.0] - 2026-12-24

The public API of both products, `SwiftCLIKitAuth` and `SwiftCLIKitAuthSSH`, is frozen on purpose:
from here a removal or an incompatible change needs 2.0.0. The list of what is frozen, and the
check that produced it, are in `project/summaries/2026-12-24_SwiftCLIKitAuth_1.0.0.md`. The named
consumer is SwiftKeychain's `KeychainTokenCache` (its `CLIAuth` trait), a `TokenCache`.

### Changed (breaking)
- `ConnectionKey.connection` is internal. It is the task-local through which `SignInGate` tells
  `ConnectionKey` which connection it is signing in, and the gate is its only setter. Public, any
  code could name a key that the connection never proved it holds, because `SSHClientIdentity`
  has a public initialiser. `ConnectionKey()` and `SignInGate` are unchanged; code that read or
  set the task-local itself must go through `SignInGate`.

### Verified
- **No 0.x type in a public signature.** A public symbol graph of both products names types from
  the standard library, Foundation, `_Concurrency`, SwiftIdentity (1.0.0), SwiftCLIKit and
  SwiftCLIKitSSH (3.1.2), and this package only. NIOSSH appears once, in a doc comment.
- **Linux.** Built and tested on Ubuntu 26.04.1 x86_64 with Swift 6.4.3: all 159 tests pass and
  there are no warnings. The test support no longer uses `OSAllocatedUnfairLock`, which is in the
  `os` module that Linux lacks; a Foundation `NSLock` box replaces it. No library code changed for
  Linux.
- **159 tests in 18 suites pass** (113 for the core, 46 for SSH). The 0.8.1 and 0.8.2 entries
  below say 46: that was the SSH run alone. 0.8.2, rerun unchanged on 2026-12-24, passes all
  159; 0.8.1 was not rerun.

### Behaviour carried into the contract
- Passphrase digest upgrading (0.8.0) stays the app's choice: `PassphraseUpgrading.never`, the
  default, asks nothing and writes nothing; `report` and `rewrite` are opt-in. Read the 0.8.0
  entry before choosing `rewrite`.

### Dependencies
- Unchanged: swift-cli-kit `from: "3.1.2"`, swift-identity `from: "1.0.0"`, swift-crypto
  `from: "5.1.2"`.
- swift-nio-ssh `from: "0.15.0"` (and swift-nio) are named for the SSH **tests** only, to drive a
  real NIOSSH client in `ConnectionPasswordWireTests`; no library target links them, and
  swift-cli-kit's `SwiftCLIKitSSH` already brings them into every graph. swift-nio-ssh is 0.x, so
  **its floor here is expected to move**: each release of it is a routine repin, and its 1.0 would
  raise the floor to `from: "1.0.0"`. Such a change is planned, not drift, and touches no public API.

## [0.8.2] - 2026-12-13

Dependency floors only; no code change. swift-cli-kit's minimum moves from 3.0.0 to 3.1.2, the
first release that admits DesignTokens 1.x (every earlier swift-cli-kit capped DesignTokens below
1.0), so a graph that includes this package can now take DesignTokens 1.x. swift-identity's
requirement moves from `"0.16.0"..<"2.0.0"` to `from: "1.0.0"`. Resolved and tested: swift-cli-kit
3.1.2, swift-identity 1.0.0, DesignTokens 1.1.0, SwiftSecureFileStore 1.0.0; 46 tests in 7 suites pass.

## [0.8.1] - 2026-12-11

The swift-identity range is widened to admit 1.0.0; no code change. swift-identity 1.0.0 is 0.16.0
promoted with a written compatibility promise: the same behaviour and API (only `Hex`, which this
package does not use, became internal). The range was `from: "0.16.0"`, which SwiftPM reads as
below 1.0.0, so an app could not resolve identity 1.0.0 alongside this package. It is now
`"0.16.0"..<"2.0.0"`; the minimum is unchanged. Built and tested (46 tests) against 1.0.0.

## [0.8.0] - 2026-12-08

An app can now have a stored passphrase digest reported or upgraded when its owner signs in.
**Opt-in:** an app that names no choice asks nothing and writes nothing, as on 0.7.0. Additive:
nothing public was removed, and every call that compiled on 0.7.0 compiles unchanged. One function
and four initialisers gained a parameter with a default, so the only code that must change is code
that names one of them as a function value by its full list of labels. The minor version carries
it because it is new public API and a higher minimum for swift-identity.

### Read this before choosing a rewrite
- **Before any process chooses `.rewrite`, every reader and every administration tool of that
  verifiers file MUST be on swift-identity 0.16.0 or later.** A reader before 0.15.0 refuses the
  whole verifiers file once it holds an upgraded digest. An administration tool before 0.16.0
  takes no lock, so its change and an upgrade can erase each other. Depending on this version
  puts your app on 0.16.0 and says nothing about the other programs that share the file.
- **A rewrite makes the signing-in process a writer of the verifiers file**, and a
  `verifiers.lock` file (empty, owner-only) appears beside it. Leave it there.
- **Each upgraded person's failed-attempt count restarts once**: it is counted under a key derived
  from the digest's salt, and the new digest has a new salt. Only after a correct passphrase.
- **Rollback.** Choosing `.never` or `.report` again stops further upgrades and undoes none. An
  upgraded digest keeps verifying on swift-identity 0.15.0 or later. Going back to a build on
  swift-identity before 0.15.0 means issuing each upgraded person a new passphrase.

### Added
- **`PassphraseUpgrading`**, the app's choice, in three values:
  - `.never`, **the default everywhere**: the `Authenticator` is asked exactly as before.
  - `.report(outcomes:)`: each store says whether the digest it verified against needs upgrading.
    Nothing is written.
  - `.rewrite(generator:parameters:outcomes:)`: an outdated digest is replaced, after every
    credential presented has verified and never otherwise. `generator` is a closure that makes the
    generator the replacement's salt is drawn from, the same shape `SignInGate` takes for session
    tokens. It has no default: this package still names no system generator. It is called once per
    authentication attempt.
- **`outcomes`**, how the app hears: a closure given swift-identity's `[PassphraseUpgrade]`, one
  per credential in the order presented, once for each set of credentials that authenticated. It
  is called before the app's admission rule and never for a refusal. Every value may be logged: a
  subject ID and two scheme identifiers, no passphrase, salt or digest. **No outcome changes a
  sign-in.**
- **A new defaulted parameter, `upgrading:`,** on `CLISignIn.signIn`, `StepUp.init`,
  `SignInGate.init` and both `ConnectionPassword` initialisers, and the stored properties
  `StepUp.upgrading` and `SignInGate.upgrading`. `CLISignIn.signIn` and `SignInGate` hand their
  choice to each lease's `StepUp`, so `AccessLease.reverify` follows it too.
- **DocC article "Upgrading stored passphrases"**, a README section of the same name, and a
  section in `AccountSignInGuide.md`.

### How each path behaves
- **Command-line sign-in** (`CLISignIn.signIn`) and **the SSH sign-in gate** (`SignInGate`): each
  source's credentials are authenticated under the choice. A source whose credentials don't
  resolve reports nothing and passes to the next, as before.
- **Step-up** (`AccessLease.reverify`): the step-up's credentials are authenticated under
  `StepUp.upgrading`. The outcome is reported once they verify, whether or not the step-up is
  then accepted.
- **SSH connection password** (`ConnectionPassword`): decided while the client waits, with nobody
  to ask. A rewrite never waits there: swift-identity tries the store's lock once, and a held lock
  gives the verdict it would have given, with the outcome `busy`. `outcomes` is awaited before
  the verdict, so it should write a log line and return. A password verified at connect is the
  gate's sign-in, so the gate asks nothing more about it.
- **`SSHKeyStore`** is unchanged. It holds no passphrase and inherits swift-identity's default, so
  a remembered key's outcome is `unsupported`.

### Changed
- **swift-identity's minimum is now 0.16.0** (`from: "0.16.0"`; was `from: "0.15.0"`).
  `Package.resolved` was resolved from the repositories `Package.swift` names, with no mirror and
  no local path: swift-identity 0.16.0; nothing else moved. swift-identity 0.16.0's own change
  reaches an app that administers a credential directory through it whatever it chooses here: its
  `IdentityDirectory` takes a lock for every change, so a directory contains `verifiers.lock`
  after the first administrative write.
- **swift-cli-kit's minimum is unchanged, 3.0.0** (3.0.3 resolved).
- **Refusal reasons, stated exactly.** With `.never` this package still reads only
  `Authenticator.authentication(for:)`, which carries no reason. With `.report` or `.rewrite` it
  calls `Authenticator.authenticate(_:upgrading:)`, whose answer does carry one; it is dropped in
  the one function that reads it (`PassphraseUpgrading.authentication(for:by:)`, not public), and
  no source, presenter, admission rule or `outcomes` closure is given it. A refusal still reads
  "Sign-in failed" and nothing else.

### Tests
- 159 tests (113 and 46; 19 new test functions, 14 of them run once for each of two paths). The outdated
  digest is not the code under test's: `Tests/UpgradeFixtures/identity-0.14.0/` is a directory
  swift-identity 0.14.0 wrote, from a scratch package pinned to `exact: "0.14.0"`; its README says
  how. Each test signs in against a private copy, against real `ReloadingCredentialStore` and
  `FileCredentialStore`.
- For each of command-line sign-in, step-up, SSH connection password and the SSH gate: the default
  leaves the directory byte for byte as it was, with no lock file; report answers `needed` for the
  0.14.0 digest and `notNeeded` for a current one and writes nothing; rewrite replaces the one
  line with exactly the digest swift-identity derives from the app's seeded generator, every other
  byte kept, and the next sign-in answers `notNeeded`; a wrong passphrase reports nothing and
  changes nothing under every choice; a store that implements none of it answers `unsupported`; a
  held lock answers `busy` while it is still held, and a later sign-in upgrades; a read-only
  verifiers file answers `failed(_, .readOnly)`. The sign-in succeeds in every one of the last
  three.
- Also: outcomes are reported before admission; `CLISignIn.signIn` hands its choice to the lease;
  credentials presented together get one outcome each; a remembered SSH key answers
  `unsupported` and still signs in.
- `IdentityFixture` and `PassphraseStoreFixture` gain `init(over:store:)`. `UpgradeFixtures` is a
  test-support target, not a product.

## [0.7.0] - 2026-12-08

### Changed
- **swift-identity's minimum is now 0.15.0** (`from: "0.15.0"`; was `from: "0.11.0"`). No library source or public API changed. `Package.resolved` was resolved from the repositories `Package.swift` names: swift-identity 0.15.0, swift-cli-kit 3.0.3, swift-crypto 5.2.0, swift-nio 2.105.3, swift-nio-ssh 0.15.3, and SwiftSecureFileStore 1.0.0, which swift-identity 0.15.0 brings in. All 140 tests pass on those versions (103 and 37).
- **swift-cli-kit's minimum is unchanged, 3.0.0.** Nothing here needs a later one. 3.0.3 is the newest version in the repository `Package.swift` names, and it is what the tests ran on.
- **What an app gets from swift-identity 0.15.0.** This package writes no passphrase digest: `PromptedPassword` and `ConnectionPassword` pass a `Passphrase` to the app's `Authenticator`, and digests are written by the app's own enrolment code through SwiftIdentity. After the upgrade:
  - A digest that code writes by default is `pbkdf2-sha512-c1` at 300,000 rounds (it was `pbkdf2-sha256-c1` at 600,000).
  - Every stored `pbkdf2-sha256-c1` digest still verifies, so nobody is signed out by upgrading.
  - A build on swift-identity before 0.15.0 cannot read a `pbkdf2-sha512-c1` digest. Once a new digest has been written, going back to an older build means reissuing those passphrases.
  - `PassphraseVerifier.roundFloor` (210,000) is now the fewest rounds a stored digest may have and still be read. Enrolment code that passes it as the round count to write throws `roundsBelowFloor(requested: 210000, floor: 220000)`; name no round count, or use `PassphraseVerifier.writeRoundFloor`.
  - An `Admission.factors` rule that compares a factor's `algorithm` with `"pbkdf2-sha256-c1"` exactly refuses a passphrase stored under the new scheme. Accept both names, or the `pbkdf2` prefix.

### Added
- **Tests for the digest change as an app meets it** (`PassphraseDigestUpgradeTests`, 3 tests): a digest written by default is reported as `pbkdf2-sha512-c1`; one stored under `pbkdf2-sha256-c1` still signs in and is reported as that; an `Admission.factors` rule naming the old scheme alone refuses the new one.

### Fixed
- **The test fixtures no longer write at the decode floor.** `IdentityFixture` and `PassphraseStoreFixture` wrote their passphrase verifiers at `PassphraseVerifier.roundFloor`, which swift-identity 0.15.0 refuses: 29 of the then 137 tests failed there (16 and 13), every one in fixture setup. Both fixtures now name no round count, so each verifier is written the way SwiftIdentity writes one by default. No assertion changed. The canned table in `Tests/SwiftCLIKitAuthTests/Fixtures.swift` still labels its passphrase factor `pbkdf2-sha256-c1`: it is a stand-in store that hashes nothing, and the one test that reads the label checks the `pbkdf2` prefix.

## [0.6.0] - 2026-12-02

### Changed
- **swift-cli-kit's minimum is now 3.0.0** (`from: "3.0.0"`; was `from: "2.8.0"`, which allowed only 2.x). No source change was needed: it builds with no changes to the code on 3.0.0, and all 137 tests pass (100 and 37). Anything that depends on this package now resolves SwiftCLIKit 3.x, so an app that also used SwiftCLIKit 2.x must move to 3.0.0 (`Documentation/MigratingTo3Guide.md` in swift-cli-kit).

## [0.5.0] - 2026-11-23

### Changed
- **swift-crypto minimum is now 5.1.2** (`from: "5.1.2"`; was `from: "3.0.0"`, which allowed only 3.x), **swift-cli-kit's minimum is now 2.8.0** (was 2.5.0) and **swift-identity's minimum is now 0.11.0** (was 0.7.1); both of those releases allow swift-crypto 5. A crypto release is usually a security fix, so the owner's rule is to stay current. **A package that depends on swift-cli-kit-auth 0.5.0 must itself allow swift-crypto 5.1.2 or later.** No source or public API change; the tests pass on 5.1.2.

## [0.4.0] - 2026-10-27

### Added

- **Cancelling a device sign-in while it waits.** Ctrl-C or Escape while a `DeviceSignIn` polls
  for approval cancels the sign-in and the flow's task; input ending ends it. When approval comes
  first, the watch stops without taking the app's next key.
  - `SignInPresenter.watchForCancel()`, with a default that never reports a cancellation, so
    existing presenters compile unchanged. `TerminalPresenter` watches for Ctrl-C and Escape.
  - A flow that throws `CancellationError` now ends the sign-in as `SignInError.cancelled`
    rather than `.failed`.

### Changed

- Requires swift-cli-kit 2.5.0, whose local-terminal `nextKey()` can be cancelled; before it, the
  watch would have held a local sign-in open after approval until a key was pressed.
- `TerminalPresenter` uses swift-cli-kit's `ANSICodes.eraseLine` in place of its own.
- The SSH over-the-wire tests use swift-cli-kit 2.4.0's public `SSHServer.listen`, and no longer
  import SwiftCLIKitSSH with `@testable`.

## [0.3.0] - 2026-10-26

### Added

- Staying signed in between command-line runs (design:
  `project/plans/completed/2026-10-26_RememberedSignIn.md`).
  - `TokenCache`, and `FileTokenCache`: a token in an owner-only file the app places. Written 0600
    and renamed into place; a missing directory is created 0700. A file others can read, a
    symlink, a directory others can write, and a file larger than any token are refused.
  - `RememberedToken`: presents the remembered token, and forgets it when it no longer signs the
    person in. A cache that can't be loaded stops the sign-in.
  - `DeviceSignIn(remembering:credential:_:)`: saves the flow's token once its subject is
    admitted, and never otherwise. Only device sign-in tokens are remembered; refresh stays in the
    app's `credential` closure.

## [0.2.0] - 2026-10-26

### Added

- `SSHPublicKeyCredential`: an SSH public key the client proved it holds, from a connection's
  `SSHClientIdentity` (a plain key only, never a certificate) or an OpenSSH line. Its
  `fingerprint` is the one `ssh-keygen -l -E sha256` prints, checked against OpenSSH's own output
  for Ed25519 and ECDSA keys.
- `SSHKeyStore`: remembered keys, a `CredentialStore` that **passes SwiftIdentity's
  `ConformanceSuite` unchanged**, claiming revocation, honeypot, expiry and algorithm records.
  - Each subject's status is read from the roster on every resolution, so revoking a subject
    stops their keys at once, and a key bound to a honeypot subject is a tripwire.
  - It reports the key type it recorded when the key was bound, never the connection's claim.
  - The file is owner-only; a shared file or a malformed line stops it at startup. Writes are
    atomic and never readable by others, even mid-write.
- `ConnectionKey`: the connection's key as a credential source.
- `SignInGate.wrap`, experience B.
  - A password verified at connect is the sign-in.
  - Otherwise the sources run in order, so an unremembered key falls through to a device sign-in.
  - A key used with another credential is then remembered for `rememberFor`.
  - The app runs with a lease, and is cancelled when the lease ends.

## [0.1.0] - 2026-10-25

First release: command-line sign-in (experience A) and passwords done to standard, at the
terminal or at SSH connect (experience C). Remembered SSH keys and the SSH sign-in gate are 0.2.

### Added

- `TerminalPresenter.readSecret` drops a paste's one trailing line break (`\n`, `\r\n` or
  `\r`): a copied line usually ends in one, and Enter can never type one into a secret. Line
  breaks inside a paste, and anything typed, are kept.
- Licence: proprietary (`LICENSE`).
- `CLISignIn.signIn`: runs sources in order. One that doesn't apply, or whose credentials don't
  resolve, passes to the next; one that throws stops the sign-in; a resolved subject the app
  doesn't admit fails at once. Every failure shows "Sign-in failed" and nothing more. The lease
  it returns can step up through the same sources.
- The package: `SwiftCLIKitAuth` and `SwiftCLIKitAuthSSH`, on swift-cli-kit 2.3.0 and
  swift-identity 0.7.1.
- `SignInPresenter`, `SignInPrompt` and `SignInError`; `CredentialSource`, `SignInContext` and
  `SourceRequirements`; `SSHSession.authentication`.
- Credential sources: `PromptedPassword` (passed on untrimmed; SwiftIdentity canonicalises),
  `PromptedCode` (spaces removed), `DeviceSignIn` (the app's closure runs the flow, so this
  package never depends on an OAuth library; any failure the person didn't choose is `.failed`),
  and `Together`, which presents several sources' credentials as one authentication and names
  the subject once.
- `Admission`: `anyone`, `subjects`, `attribute(_:equals:)`, `minimumAssurance`, `factors` (a
  factor with no recorded algorithm fails), `custom`, and `all` (an empty list admits no one).
- `ConnectionPassword`, an `SSHClientVerifier`: an SSH password becomes a SwiftIdentity
  `Passphrase` for the username, resolved through `Authenticator.authentication(for:)` and then
  the app's `admits` rule. A wrong password, an unknown user or an unadmitted subject gets no
  session; an admitted one's sessions carry the `Authentication`.
- `TerminalPresenter`, a line-oriented `SignInPresenter` over any `TerminalBackend`, SSH
  included: secrets through `SecureField` (masked, pasted whole, F2 to reveal, masked again on
  Enter), Ctrl-C and Escape cancel, end of input ends, CRLF line endings, no alternate screen,
  and control, format and separator characters in anything shown replaced with U+FFFD.
- `AccessLease`, `LeaseEnd` and `StepUp`: an admitted session's lifetime. The lease mints a
  `SessionStore` token and re-resolves it every `reresolveEvery`, so revoking the subject ends it
  within one interval; it never keeps the sign-in credentials. `reverify(minimum:maximumAge:)`
  steps up for the same subject only.

[Unreleased]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.8.2...v1.0.0
[0.8.2]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/jpurnell/swift-cli-kit-auth/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/jpurnell/swift-cli-kit-auth/releases/tag/v0.1.0

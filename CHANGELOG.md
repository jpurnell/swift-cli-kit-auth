# Changelog

All notable changes to swift-cli-kit-auth will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
  `project/plans/proposals/2026-10-26_RememberedSignIn.md`).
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

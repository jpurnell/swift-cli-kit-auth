# swift-cli-kit-auth 1.0.0 — release record

**Date:** 2026-12-24. **Tag:** `v1.0.0`. **Signed off:** the owner approved the frozen list below, including `ConnectionKey.connection` made internal, on 2026-12-24.
**Bar:** tier L of the release-train proposal (`development-guidelines-project/plans/proposals/ShippedBarAndReleaseTrain.md` §4).
**Named consumer:** SwiftKeychain's `KeychainTokenCache` (trait `CLIAuth`), a `TokenCache`.

## Frozen public API

Both products, read from `swift package dump-symbol-graph --minimum-access-level public` on the
release tree (Swift 6.4.3, macOS). The graph holds 207 public symbols; the ones not listed here are
members the types get from their conformances (`OptionSet`/`SetAlgebra` on `SourceRequirements`,
`Actor` isolation helpers on the two actors, `!=` from `Equatable`, `localizedDescription` from
`Error`, and SwiftIdentity's `Credential` defaults on `SSHPublicKeyCredential`). Those come with
the conformances and are frozen through them.

### SwiftCLIKitAuth

| Type | Public members |
|---|---|
| `protocol SignInPresenter` | `show(_:)`, `readText(_:)`, `readSecret(_:)`, `progress(_:)`, `watchForCancel()` (default provided) |
| `struct TerminalPresenter` | `init(backend:revealKey:)` and the five `SignInPresenter` methods |
| `enum SignInError` | `cancelled`, `inputEnded`, `failed` |
| `enum SignInPrompt` | `visit(userCode:verificationURI:verificationURIComplete:)`, `failed` |
| `protocol CredentialSource` | `requirements`, `credentials(_:)` |
| `struct SourceRequirements` (OptionSet) | `rawValue`, `init(rawValue:)`, `interaction`, `showsURL`, `readsSecret`, `network` |
| `struct SignInContext` | `init(presenter:subjectID:)`, `presenter`, `subjectID` |
| `struct PromptedPassword` | `init(subjectHint:)`, `subjectHint`, `requirements`, `credentials(_:)` |
| `struct PromptedCode` | `init(subjectHint:)`, `subjectHint`, `requirements`, `credentials(_:)` |
| `struct DevicePrompt` | `init(userCode:verificationURI:verificationURIComplete:)`, `userCode`, `verificationURI`, `verificationURIComplete` |
| `struct DeviceSignIn` | `Flow`, `TokenFlow`, `init(_:)`, `init(remembering:credential:_:)`, `requirements`, `credentials(_:)` |
| `struct RememberedToken` | `init(cache:credential:)`, `requirements`, `credentials(_:)` |
| `struct Together` | `init(_:)` (variadic), `requirements`, `credentials(_:)` |
| `protocol TokenCache` | `load()`, `save(_:)`, `clear()` — **the type SwiftKeychain conforms to** |
| `struct FileTokenCache` | `init(url:)`, `url`, `maximumBytes`, `load()`, `save(_:)`, `clear()`; `Failure`: `readableByOthers(path:)`, `directoryWritableByOthers(path:)`, `notARegularFile(path:)`, `tooLarge(path:)`, `emptyToken`, `writeFailed(path:)` |
| `struct Admission` | `admits(_:)`, `anyone`, `subjects(_:)`, `attribute(_:equals:)`, `minimumAssurance(_:)`, `factors(_:)`, `custom(_:)`, `all(_:)` |
| `enum CLISignIn` | `signIn(sources:authenticator:admission:presenter:sessions:lifetime:reresolveEvery:now:clock:upgrading:generator:)` |
| `enum LeaseEnd` | `signedOut`, `expired`, `revoked` |
| `struct StepUp` | `init(sources:authenticator:presenter:upgrading:)`, `sources`, `authenticator`, `presenter`, `upgrading` |
| `actor AccessLease` | `init(authentication:sessions:lifetime:reresolveEvery:stepUp:now:clock:generator:)`, `minimumReresolveInterval`, `authentication`, `isActive`, `ended`, `end()`, `reverify(minimum:maximumAge:)` |
| `struct PassphraseUpgrading` | `never` (the default everywhere), `report(outcomes:)`, `rewrite(generator:parameters:outcomes:)` |

### SwiftCLIKitAuthSSH

| Type | Public members |
|---|---|
| `struct SSHPublicKeyCredential` | `kind`, `init?(openSSH:)`, `init?(_: SSHClientIdentity)`, `openSSH`, `keyType`, `fingerprint` (plus `Credential` requirements) |
| `actor SSHKeyStore` (a `CredentialStore`) | `init(url:subjects:now:audit:)`, `resolve(_:)`, `resolveVerifying(_:)`, `resolveVerifying(_:upgrading:)`, `subject(for:)`, `bind(_:to:until:)`, `unbind(_:)`; `Failure`: `malformedLine(_:)`, `readableByOthers(path:)`, `writeFailed(path:)`, `invalidSubjectID`, `invalidExpiry` |
| `struct ConnectionKey` | `init()`, `requirements`, `credentials(_:)` |
| `struct SignInGate` | `init(sources:authenticator:admission:keys:rememberFor:sessions:sessionLifetime:reresolveEvery:now:clock:upgrading:generator:)`, `sources`, `authenticator`, `admission`, `keys`, `rememberFor`, `upgrading`, `wrap(_:)` |
| `struct ConnectionPassword` (an `SSHClientVerifier`) | `init(authenticator:upgrading:admits:)`, `init(authenticator:admission:upgrading:)`, `methods`, `verify(_:)` |
| `extension SSHSession` (SwiftCLIKitSSH) | `authentication` |

### Narrowed for 1.0

- `ConnectionKey.connection` (`@TaskLocal`): public through 0.8.2, internal in 1.0.0. `SignInGate`
  is its only setter, and since `SSHClientIdentity` has a public initialiser, a public task-local
  let any code name a key the connection never proved it holds. No consumer used it.

### Not public (`package` or internal), by design

`SignInRun` and `SignInRun.authenticate` (`package`), `PassphraseUpgrading.authentication(for:by:)`
(`package`: the one function that drops a refusal's reason), `OutcomeObservingSource` (internal).

## Rule 6: no 0.x type in a public signature

The modules named by any type in a public declaration or conformance of either product: the
standard library, `_Concurrency`, Foundation, SwiftIdentity (1.0.0), SwiftCLIKit and
SwiftCLIKitSSH (3.1.2), and this package. No precise identifier in either graph points into a NIO
module. "NIOSSH" occurs once, in the prose of a doc comment.

swift-nio-ssh (0.15.4 resolved; 0.15.5 upstream) and swift-nio are named on the SSH test target
only. swift-cli-kit 3.1.2's `SwiftCLIKitSSH` target links NIOSSH itself, so every consumer already
resolves it. Its floor here is expected to move (D4, the owner, 2026-12-24).

## Linux

Starscream (Ubuntu 26.04.1 LTS, x86_64, kernel 7.0.0), Swift 6.4.3, from an rsync'd copy with
`swift package --disable-dependency-cache resolve`, per item 20 of the release-train proposal.

- First run (the 0.8.2 tree): the libraries built; the core test target did not, because two
  test-support files used `OSAllocatedUnfairLock` from the `os` module. README had claimed Linux
  since 0.1.0 with no run recorded.
- Fix: a Foundation `NSLock` box (`Tests/SwiftCLIKitAuthTests/Support/Locked.swift`).
  `Synchronization.Mutex` was not used because it needs macOS 15, above the macOS 14 floor.
- Result: see "Final runs" below.

## Final runs (the release tree)

- **macOS** (arm64, macOS 27.2, Swift 6.4.3): `swift test` — 113 tests in 11 suites and 46 tests
  in 7 suites pass, 159 in all; no warnings.
- **Linux** (Starscream, as above): `swift build --build-tests && swift test` — the same 159 pass;
  no compiler warnings.
- **Quality gate** (`quality-gate --check all --no-cache`, 3.17.0), on the release tree:

  ```
  ✅ Quality Gate: PASSED
     53 of 53 checkers
     Silenced findings: 1 acknowledged (reason validated) · 0 suppressed (not validated)
       acknowledged by form: // Justification: 1
       by checker: concurrency 1 acknowledged
  ```

  0 errors, 0 warnings. The one acknowledged finding is the `// Justification:` comment that the
  concurrency rules require on `Locked`'s `@unchecked Sendable` (test support); no suppression
  comment, no config exclusion, no `QG_SKIP`.

## Still open

- ~~The owner signs off the frozen list above.~~ Approved 2026-12-24.
- ~~Tag `v1.0.0`, push with `--follow-tags`, record `git ls-remote --tags origin`.~~ Done
  2026-12-24 (annotated tag; the pre-push hook ran the gate with `--release-boundary` and passed):

  ```
  dc3fbcc2a60d375e6c645ffd21f28a1059e688fe	refs/heads/main
  187669a18bc8eb768a08df23a90fe698463456a6	refs/tags/v1.0.0
  dc3fbcc2a60d375e6c645ffd21f28a1059e688fe	refs/tags/v1.0.0^{}
  ```

  CI on `main` for that push (run 51605988887) was still queued after 9 minutes and was not
  seen to finish. The nightly runs since 2026-12-18 fail at the workflow's "Checkout corpus"
  step (a telemetry checkout timing out), not at a check.
- ~~SwiftKeychain repins `from: "1.0.0"` and resolves `KeychainTokenCache` against the tag from a
  clean resolve (rule 5).~~ Done 2026-12-24, reported by the SwiftKeychain session (Swift 6.4.3,
  macOS arm64): manifest `from: "0.4.0"` → `from: "1.0.0"`; `swift package update
  --enable-all-traits swift-cli-kit-auth` resolved it at 1.0.0 (`dc3fbcc`), swift-identity at
  1.0.0, nothing else moved. `KeychainTokenCache` builds with no code change; `swift test
  --enable-all-traits` (CLIAuth and OAuth) passes 69 tests in 8 suites with 0 warnings, and 51 in
  6 suites with no traits. That repin is committed in SwiftKeychain and pushed when its owner says.
- Stack-map overlay diff (gate G7): prepared for the owner, not written. Below.

## Prepared overlay diff (G7; not applied)

`StackMapKit/overlay/overlay.json`, node `swift-cli-kit-auth`. `status` is already `"shipped"`
(set 2026-12-04 at v0.6.0, before the release-train bar existed); only `note` changes. The old
note's "used by SwiftKeychain and SwiftPushInbox" was not so: SwiftKeychain names it behind the
`CLIAuth` trait, which nothing enabled, and SwiftPushInbox mentions it in a comment.

```diff
- "note": "2026-12-04: v0.6.0 (6 tags, 137 tests), last commit 2026-12-02; used by SwiftKeychain and SwiftPushInbox (shipped). Raised from maturing on that use; ..."
+ "note": "2026-12-24: v1.0.0 to tier L of the release-train bar: public API of both products frozen (list in project/summaries/2026-12-24_SwiftCLIKitAuth_1.0.0.md), no 0.x type in a public signature, 159 tests pass on macOS and on Linux (Starscream). Named consumer: SwiftKeychain KeychainTokenCache (trait CLIAuth), shipped once it resolves the tag. Earlier: 2026-12-04 at v0.6.0 the note said it was used by SwiftKeychain and SwiftPushInbox; neither resolved it in use then."
```

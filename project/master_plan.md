# swift-cli-kit-auth Master Plan

**Purpose:** Source of truth for project vision, architecture, and goals.

---

## Project Overview

### Mission
Account sign-in for SwiftCLIKit apps, on SwiftIdentity: establish **who** someone is (a SwiftIdentity
`Subject`), **how strongly** that was proven, and **whether the app admits them**, from a local
terminal or over SSH. Apps that don't need accounts pay nothing; apps that do add only the packages
for the methods they use.

**Design:** `SwiftCLIKit/project/plans/proposals/2026-10-20_SwiftCLIKitAuth.md`, approved
2026-10-24 (rev 7), with revs 8 and 9 decided by the user. That proposal is the authority; this
plan tracks delivery.

### Target Users
- Authors of command-line tools that call an account-bound service (`mytool login`, experience A).
- Authors of SSH apps that need accounts (experiences B and C), built on `SwiftCLIKitSSH`.

### Key Differentiators
- **It decides nothing about identity.** Verifying who someone is stays in SwiftIdentity's
  `Authenticator`; this package gathers credentials, shows prompts, admits, and holds the session.
- **Refusals stay private.** It consumes `Authenticator.authentication(for:)`, the statically
  dispatched form, so no layer here can print a reason. Every refusal reads "Sign-in failed".
  Since 0.8.0 that is true as written only for the default: when the app asks about digest
  upgrades, `Authenticator.authenticate(_:upgrading:)` is called, whose answer carries the reason,
  and one non-public function (`PassphraseUpgrading.authentication(for:by:)`) drops it. The
  property now rests on that function, not on the type system.
- **No method's package is a dependency.** Device sign-in takes the app's closure, so swift-oauth is
  the app's dependency, not ours (rev 9).

---

## Architecture

### Technology Stack
- **Language:** Swift 6.2+
- **Build System:** Swift Package Manager
- **Testing:** Swift Testing framework
- **Concurrency:** Swift 6 strict concurrency throughout
- **Dependencies:** `swift-cli-kit` ≥ 3.1.2 (`SwiftCLIKit`, `SwiftCLIKitSSH`), `swift-identity`
  ≥ 1.0.0, and `swift-crypto` ≥ 5.1.2 (SSH key fingerprints; already resolved through
  swift-identity). No other library dependency, by design. The SSH tests also name swift-nio and
  swift-nio-ssh, already resolved through swift-cli-kit, to drive a real NIOSSH client.
- **swift-nio-ssh's floor is expected to move** (decided by the owner 2026-12-24, D4 of the 1.0
  one-pager): it is 0.x (0.15.5 on 2026-12-16) and named for the SSH tests only, so each release
  is a routine repin here and its 1.0 would raise the floor to `from: "1.0.0"`. Read such a change
  as planned, not as drift; it touches no public API.
- **Platforms:** macOS 14, iOS 17, visionOS 1, and Linux. Linux was claimed in the README from
  0.1.0 with no run recorded; the first run was 2026-12-24 (Ubuntu 26.04.1 x86_64, Swift 6.4.3,
  on Starscream), which needed a test-support change only.

### Module Structure

```
Sources/SwiftCLIKitAuth/      presenting, credential sources, admission, the lease, CLI sign-in;
                              remembered tokens (0.3)
Sources/SwiftCLIKitAuthSSH/   ConnectionPassword (0.1); SignInGate, SSHKeyStore (0.2)
```

### Key Types

| Type | Purpose |
|------|---------|
| `SignInPresenter` / `TerminalPresenter` | How a sign-in talks to the person; the terminal one draws over any `TerminalBackend`, reading keys with `nextKey()` |
| `CredentialSource` | One way to obtain credentials: `PromptedPassword`, `PromptedCode`, `DeviceSignIn`, `Together` |
| `Admission` | Who the app admits: subjects, attributes, minimum assurance, factor algorithms, custom |
| `AccessLease` | An admitted session's lifetime: re-resolves a `SessionStore` token on an interval; step-up via `reverify` |
| `CLISignIn` | Experience A: run sources, authenticate, admit, and return a lease |
| `TokenCache` / `FileTokenCache` | Where a remembered device token lives between runs; owner-only file, refused if exposed |
| `RememberedToken` | Presents the remembered token; forgets it when it no longer signs the person in |
| `SSHKeyStore` / `ConnectionKey` / `SignInGate` | Experience B: remembered SSH keys, and the gate that signs each SSH connection in |
| `PassphraseUpgrading` | The app's choice about a stored passphrase digest at sign-in: `never` (default), `report`, or `rewrite` with the app's generator; and the closure told the outcomes. The one place an `Authenticator` is asked (0.8) |
| `ConnectionPassword` | An `SSHClientVerifier`: the SSH password, resolved through the `Authenticator` and admitted, attached as the session's `Authentication` |

### Data Flow

```
CredentialSource(s) ──credentials──▶ Authenticator (SwiftIdentity) ──Authentication?──▶ Admission
        ▲ prompts                                                                       │ admitted
SignInPresenter ◀────────────────────── "Sign-in failed" ◀──── refused ─────────────────┤
                                                                                        ▼
                                           SessionStore.mint ──token──▶ AccessLease (re-resolves)
```

---

## Core Architectural Decisions

1. **A companion package, not a SwiftCLIKit product** (proposal ADR 1): SwiftCLIKit exposes seams
   and never takes the dependency.
2. **Built on SwiftIdentity; defines no identity** (proposal ADR 2).
3. **Fail closed:** a source that throws stops the attempt and never falls through to the next;
   a lease whose re-resolution fails ends the session.
4. **The lease re-resolves a session token, never the credentials** (rev 9): no secret is kept,
   no KDF re-runs; revocation at an IdP takes effect at the next sign-in.
5. **Device sign-in takes a closure** (rev 9), so this package never depends on swift-oauth.
6. **The app chooses whether a stored digest is upgraded** (0.8.0, the owner's decision): this
   package doesn't own the credential store, so it passes the choice through, defaults to asking
   nothing, takes the salt's generator from the app, and hands every outcome back. No outcome
   changes a sign-in.

---

## Current Status

### What's Working
- [x] Repository scaffolded from development-guidelines v2.5.0 (2026-10-25).
- [x] Prerequisites shipped: SwiftCLIKit 2.2.0 (identity seam, `AuthMode.verifier`), 2.3.0 (SSH
      key input); SwiftIdentity 0.7.1; swift-oauth 1.0.0-beta.9 (device grant, `SwiftOAuthIdentity`).

### What's Next
- [x] 0.1.0 released 2026-10-25: public repository `jpurnell/swift-cli-kit-auth`, proprietary licence (the user's decisions), CI green.
- [x] 0.2.0 released 2026-10-26 (PR #1), CI on `main` green.
- [x] 0.3.0 released 2026-10-26 (PR #2), CI on `main` green.
- [x] 0.4.0 released 2026-10-27 (PR #3), CI on `main` green.
- [x] 0.5.0 released 2026-11-23: swift-crypto 5.1.2, swift-cli-kit 2.8.0 and swift-identity 0.11.0 are the minimums.
- [x] 0.6.0 released 2026-12-02: swift-cli-kit 3.0.0 is the minimum.
- [x] 0.7.0 prepared 2026-12-08: swift-identity 0.15.0 is the minimum, resolved from the repository
      `Package.swift` names; swift-cli-kit's minimum stays 3.0.0 (3.0.3 resolved). The test fixtures
      write passphrase verifiers at the default round count, because 0.15.0 refuses a write at
      `PassphraseVerifier.roundFloor`; three tests cover the digest change as an app meets it.
      140 tests pass. Earlier the same day this was recorded as blocked, because 0.15.0 was not yet
      in that repository; it was published later that day.
- [x] 0.7.0 tagged and pushed: `v0.7.0` is on the public repository at the 0.7.0 commit (seen
      2026-12-08). CI on `main` was not looked at when this line was ticked.
- [x] 0.8.0 prepared 2026-12-08: `PassphraseUpgrading` passes the app's choice about upgrading a
      stored passphrase digest through command-line sign-in, step-up, the SSH gate and the SSH
      connection password; swift-identity 0.16.0 is the minimum; swift-cli-kit's stays 3.0.0.
      159 tests pass.
- [x] 0.8.1 prepared 2026-12-11: the swift-identity range widened to `"0.16.0"..<"2.0.0"` to admit 1.0.0.
- [x] 0.8.2 prepared 2026-12-13: dependency floors only, no code change. swift-cli-kit `from: "3.1.2"`
      (the first release that admits DesignTokens 1.x; every earlier one capped it below 1.0) and
      swift-identity `from: "1.0.0"`. Resolved: swift-cli-kit 3.1.2, swift-identity 1.0.0, DesignTokens
      1.1.0, SwiftSecureFileStore 1.0.0. "46 tests pass" was recorded here; that was the SSH run
      alone. All 159 pass (rerun unchanged 2026-12-24).
- [x] ~~Tag and push 0.8.0 (`v0.8.0`), then check CI on `main`.~~ `v0.8.0`, `v0.8.1` and `v0.8.2`
      are all on `origin` (seen 2026-12-24 with `git ls-remote`). This item outlived the tags by
      two releases; CI on `main` was not looked at for them.
- [x] 1.0.0 prepared 2026-12-24 (see Roadmap, 1.0): public API frozen, `ConnectionKey.connection`
      made internal, Linux run recorded, 159 tests in 18 suites pass on macOS and Linux.
- [x] Owner signed off the frozen API list 2026-12-24 (with `ConnectionKey.connection` internal) and approved the tag and push.
- [x] `v1.0.0` tagged and pushed 2026-12-24; `git ls-remote` shows it at `dc3fbcc`. CI for that push was queued and not seen to finish.
- [x] SwiftKeychain repinned `from: "1.0.0"` and resolved `KeychainTokenCache` (trait `CLIAuth`)
      against the tag 2026-12-24, no code change, 69 tests pass: the named consumer (bar rule 5).

---

## Quality Standards

### Code Quality
- All code follows `coding_rules.md`
- TDD: failing tests before implementation
- Documentation for all public APIs
- No warnings in build output
- Quality gate: 0 errors, 0 warnings before every commit

### Documentation Quality
- DocC comments for all public functions
- Usage examples in documentation
- Articles for complex topics

---

## Collaboration Principles

### AI as Sparring Partner, Not Oracle

AI proposes; the human interrogates. High AI confidence triggers harder questions, not faster acceptance.

- **Interrogate confident outputs.** When the AI states something with certainty, ask for the counterargument before accepting.
- **Demand counterarguments.** Before locking in an approach, require an explicit case for the strongest alternative.
- **Sit with discomfort.** Resist the pull to take the first plausible answer.

This principle is operationalized in the **Adversarial Review** step of `design_proposal.md`.

---

## Roadmap

### 0.1: experiences A and C (released as 0.1.0, 2026-10-25)
- [x] `TerminalPresenter`, `PromptedPassword`, `PromptedCode`, `DeviceSignIn`, `Together`
- [x] `Admission`, `AccessLease`, `CLISignIn`
- [x] `ConnectionPassword` (SSH password at connect, through `AuthMode.verifier`)
- [x] `AccountSignInGuide.md`

### 0.2: experience B (released as 0.2.0, 2026-10-26)
- [x] `SSHPublicKeyCredential`, `SSHKeyStore` (passes SwiftIdentity's `ConformanceSuite`), `ConnectionKey`
- [x] `SignInGate`

### 0.3: staying signed in between runs (released as 0.3.0, 2026-10-26)
0.1 deferred this to "0.2, next to `SSHKeyStore`"; it got its own proposal instead
(`2026-10-26_RememberedSignIn.md`, approved 2026-10-26: tokens only, refresh in the app, the app
places the file).
- [x] `TokenCache`, `FileTokenCache`
- [x] `RememberedToken`, `DeviceSignIn(remembering:credential:_:)`

### 0.4: cancelling a device sign-in while it waits (released as 0.4.0, 2026-10-27)
Raised after 0.3.0. Needed SwiftCLIKit 2.5.0 first: a local terminal's `nextKey()` blocked a
thread and ignored cancellation, so a watch for Ctrl-C would have outlasted the sign-in and taken
the app's next key. 2.4.0's `SSHServer.listen` and `ANSICodes.eraseLine` came from the same list.
- [x] `SignInPresenter.watchForCancel()`; `DeviceSignIn` races its flow against it
- [x] SSH wire tests without `@testable`; `ANSICodes.eraseLine`

### 0.8: upgrading a stored passphrase digest at sign-in (prepared as 0.8.0, 2026-12-08)
Not on any earlier roadmap: it follows swift-identity 0.16.0, which added the capability the same
day. 0.7.0's notes said "this package writes no digest", and that is still so: the store writes,
and only when the app chooses `rewrite`.
- [x] `PassphraseUpgrading` (`never`, `report`, `rewrite`), `upgrading:` on `CLISignIn.signIn`,
      `StepUp`, `SignInGate`, `ConnectionPassword`
- [x] Tests against a directory swift-identity 0.14.0 wrote; DocC article, README, guide

### 1.0: the frozen contract (prepared 2026-12-24)
Asked for by the owner on 2026-12-24 so SwiftKeychain can freeze `KeychainTokenCache`, a
`TokenCache`; the plan is the 1.0 one-pager (local, untracked). Not on any earlier roadmap.
- [x] Public symbol graph of both products: no 0.x type in a public signature (NIOSSH only in
      one doc comment). The frozen list is in `project/summaries/2026-12-24_SwiftCLIKitAuth_1.0.0.md`.
- [x] `ConnectionKey.connection` internal: the only breaking change.
- [x] Linux: built and tested on Starscream; `OSAllocatedUnfairLock` in test support replaced with
      an `NSLock` box.
- [x] CHANGELOG link references added (there were none before 1.0.0).
- [x] Owner sign-off, tag, push (2026-12-24); SwiftKeychain resolves the tag.

### Future
- Proposal §14: SSH certificates (blocked upstream), biometric unlock, a SwiftUI presenter,
  authorization-code + loopback for desktop CLIs, Keychain-backed stores (including a Keychain
  `TokenCache`).

---

**Last Updated:** 2026-12-24 (1.0.0 prepared: Technology Stack gains swift-crypto, the expected movement of swift-nio-ssh's floor (D4) and the platforms with the first Linux run; Current Status strikes through the stale "tag and push 0.8.0" item, whose tags (and 0.8.1's and 0.8.2's) were already on `origin`, corrects the 0.8.2 test count from 46 to 159, and adds 1.0.0 with its open items; Roadmap gains a 1.0 section. Earlier: 2026-12-13 (0.8.2 prepared: floors repinned to swift-cli-kit 3.1.2 and swift-identity 1.0.0 to unblock DesignTokens 1.x, Technology Stack and Current Status reconciled; the 0.8.2 tag and push are the open item. Earlier: 2026-12-11 (0.8.1 prepared: the swift-identity range is widened to `"0.16.0"..<"2.0.0"` to admit 1.0.0, no code change, built and tested against 1.0.0; the 0.8.1 tag and push are the open item. Earlier: 2026-12-08 (0.8.0 prepared: `PassphraseUpgrading` added to Key Types, decision 6 added, the swift-identity minimum in Technology Stack raised to 0.16.0, the "Refusals stay private" differentiator qualified for the non-default choices, the 0.7.0 tag item ticked, and a 0.8 roadmap section added; the 0.8.0 tag and push are the open item. Earlier the same day: 0.7.0 prepared: the swift-identity minimum is 0.15.0, in Technology Stack too, which still said 0.7.1; 0.5.0, 0.6.0 and 0.7.0 added to Current Status, which stopped at 0.4.0; the tag and push are the open item. Earlier: 2026-12-02 (0.6.0: the minimum swift-cli-kit is 3.0.0, built and tested with no code change. Earlier: 2026-10-27 (0.4.0 released after the merge's CI passed, on SwiftCLIKit 2.5.0 from the public repository; the finished 0.1 checklist moved to completed. Earlier the same day: 0.4 built: a device sign-in can be cancelled while it waits, on SwiftCLIKit 2.4.0 and 2.5.0, both made for it.) Earlier: 2026-10-26 (0.3.0 released after the merge's CI passed. Earlier the same day: 0.3 built from its approved proposal; 0.2.0 released, its roadmap items ticked, which the 0.2 PR left open. 0.1.0 released 2026-10-25.)))))

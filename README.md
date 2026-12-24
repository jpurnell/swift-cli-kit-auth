# swift-cli-kit-auth

Account sign-in for [SwiftCLIKit](https://github.com/jpurnell/swift-cli-kit) apps, on
[SwiftIdentity](https://github.com/jpurnell/swift-identity).

**Status: 1.0.0.** The public API of both products is frozen: a removal or an incompatible
change needs 2.0. Tested on macOS and on Linux (Ubuntu x86_64). Command-line sign-in (a password, a one-time code, or an OAuth device
sign-in) that can stay signed in between runs, SSH password sign-in, and SSH apps with accounts:
remembered SSH keys and an SSH sign-in gate. A stored passphrase digest can be upgraded when its
owner signs in, if the app asks.

```swift
dependencies: [
    .package(url: "https://github.com/jpurnell/swift-cli-kit-auth.git", from: "1.0.0"),
]
```

## What it does

- **SwiftIdentity decides who someone is** and how strongly that was proven. This package
  gathers the credentials, asks your app whether it admits them, and holds the session.
- **A refusal never says why.** Every refusal reads "Sign-in failed"; the reason goes to
  SwiftIdentity's audit trail only.
- **It depends on swift-cli-kit and swift-identity only**, plus swift-crypto for SSH key
  fingerprints, which swift-identity already brings in. A sign-in method's own package, such as
  swift-oauth for device sign-in, is your app's dependency, never this one's.

## What 0.1 includes

- `CLISignIn.signIn` with `PromptedPassword`, `PromptedCode`, `DeviceSignIn` (your app runs the
  OAuth flow) and `Together` for two factors; `TerminalPresenter` draws over any SwiftCLIKit
  `TerminalBackend`, local or SSH.
- `ConnectionPassword`: an SSH password checked during SSH authentication, so a wrong one never
  gets a session.
- `Admission` rules and `AccessLease`, which re-checks a session token, never the credentials,
  so a revoked subject is signed out within one interval.

## What 0.2 adds

- `SSHKeyStore` and `SignInGate`: an SSH key used once alongside another sign-in is remembered,
  so the next connection goes straight in. Revoking the person stops their keys at once.

## What 0.3 adds

- `RememberedToken`, `DeviceSignIn(remembering:)` and `FileTokenCache`: after `mytool login`, later
  runs are signed in until the token stops resolving. Only device sign-in tokens are remembered.

## What 0.4 adds

- Ctrl-C or Escape cancels a device sign-in while it waits for approval, and stops the flow's
  polling. Requires swift-cli-kit 3.1.2 and swift-crypto 5.1.2 or later.

## What 0.7 changes

- Requires swift-identity 0.15.0, whose default passphrase digest is `pbkdf2-sha512-c1` at 300,000
  rounds. This package writes no digest; your enrolment code does, through SwiftIdentity. Stored
  `pbkdf2-sha256-c1` digests still verify. A build on swift-identity before 0.15.0 cannot read a
  new digest, and an `Admission.factors` rule that names `pbkdf2-sha256-c1` exactly needs the new
  name added. See [CHANGELOG.md](CHANGELOG.md).

## What 0.8 adds

- `PassphraseUpgrading`: your app's choice about upgrading a stored passphrase digest at sign-in,
  passed through to SwiftIdentity, which this version requires at 1.0.0 or later. The default changes
  nothing. See below.

## What 1.0 means

- The public API of `SwiftCLIKitAuth` and `SwiftCLIKitAuthSSH` is the contract; every public type
  in a signature comes from this package, SwiftIdentity 1.x, SwiftCLIKit 3.x, Foundation or the
  standard library. No 0.x package's type is part of it.
- One narrowing from 0.8.2: `ConnectionKey.connection`, the task-local `SignInGate` sets, is
  internal. `ConnectionKey()` and `SignInGate` work as before.
- `PassphraseUpgrading.never` stays the default: nothing is upgraded unless your app asks.

## Upgrading stored passphrases

A passphrase digest written by an older SwiftIdentity still verifies, and can only be replaced
when its owner signs in. This package doesn't own your credential store, so your app chooses:

| `PassphraseUpgrading` | What happens at a sign-in |
|---|---|
| `.never` (**the default**) | Nothing is asked and nothing is written. An app that names no choice behaves as it did on 0.7.0. |
| `.report(outcomes:)` | Each store says whether the digest it verified needs upgrading. Nothing is written. |
| `.rewrite(generator:parameters:outcomes:)` | An outdated digest is replaced, after every credential has verified and never otherwise. The salt comes from your generator. |

```swift
let upgrading = PassphraseUpgrading.rewrite(generator: { SystemRandomNumberGenerator() }) { upgrades in
    for upgrade in upgrades { log(String(describing: upgrade)) }
}
```

Pass the same value to `CLISignIn.signIn(…upgrading:…)`, `SignInGate(…upgrading:…)`,
`ConnectionPassword(authenticator:upgrading:)` and any `StepUp` you build yourself. `outcomes`
gets SwiftIdentity's `PassphraseUpgrade` values (`notNeeded`, `needed`, `upgraded`, `superseded`,
`busy`, `failed`, `unsupported`) once per successful authentication, and never for a refusal.
They name a subject and two schemes and can be logged. **No outcome changes a sign-in**: a store
that is busy, read-only or doesn't support upgrades signs the person in all the same.

**The order matters.** Before any process chooses `.rewrite`:

1. Every program that **reads** the verifiers file and every **administration tool** that changes
   it MUST be on SwiftIdentity 0.16.0 or later. A reader before 0.15.0 refuses the whole file once
   it holds an upgraded digest; an administration tool before 0.16.0 takes no lock, so its change
   and an upgrade can erase each other. Depending on this package covers your app only.
2. Optionally run with `.report` and count the `needed` outcomes.
3. Then choose `.rewrite`.

What a rewrite changes on disk and in behaviour:

- **A new file, `verifiers.lock`,** appears beside the verifiers file: empty, owner-only, and the
  lock both an upgrade and an administrative change take. Leave it there.
- The signing-in process needs write access to the verifiers file and its directory. Without it
  sign-ins still succeed and the outcome is `failed`.
- **Each upgraded person's failed-attempt count restarts once**, because it is counted under a key
  derived from the digest's salt and the new digest has a new salt. It happens only after a
  correct passphrase.
- An SSH connection password is never held up: the lock is tried once and never waited for, and a
  held lock is the outcome `busy`.

**Rollback.** Going back to `.never` or `.report` stops further upgrades and undoes none; upgraded
digests keep verifying on SwiftIdentity 0.15.0 or later, and `verifiers.lock` can stay. There is
no way back to a build on SwiftIdentity before 0.15.0 short of issuing each upgraded person a new
passphrase.

See **[AccountSignInGuide.md](AccountSignInGuide.md)**.

## Requirements

- Swift 6.2+
- macOS 14+, iOS 17+ or visionOS 1+, or Linux (built and tested on Ubuntu 26.04 x86_64)

## License

Proprietary. Copyright (c) 2026 Justin Purnell. All rights reserved. See [LICENSE](LICENSE).

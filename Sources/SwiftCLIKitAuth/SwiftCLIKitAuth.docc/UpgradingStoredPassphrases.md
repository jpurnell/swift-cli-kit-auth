# Upgrading stored passphrases

Let a person's stored passphrase digest be brought up to date when they sign in, if your app
chooses to.

## Overview

A credential store keeps a slow digest of each passphrase, and the scheme a deployment writes
changes over time: SwiftIdentity 0.15.0 began writing `pbkdf2-sha512-c1` where earlier versions
wrote `pbkdf2-sha256-c1`. An old digest still verifies. It can only be replaced when its owner
signs in, because that is the one moment the passphrase is known.

SwiftIdentity 0.16.0 can do that, and this package passes the choice through. It doesn't own your
credential store, so it doesn't choose for you: ``PassphraseUpgrading`` has three values, and the
default is the one that changes nothing.

| Choice | Asks the store | Writes the store |
|---|---|---|
| ``PassphraseUpgrading/never`` (the default) | no | no |
| ``PassphraseUpgrading/report(outcomes:)`` | yes | no |
| ``PassphraseUpgrading/rewrite(generator:parameters:outcomes:)`` | yes | yes, after a correct passphrase |

An app that names no choice behaves exactly as it did before: nothing is asked, nothing is
written, and no new file appears.

## Choosing

Make one value and pass it wherever your app signs people in.

```swift
import SwiftCLIKitAuth
import SwiftIdentity

func signIn(
    people: ReloadingCredentialStore, presenter: any SignInPresenter,
    log: @escaping @Sendable (String) -> Void
) async throws -> AccessLease {
    let upgrading = PassphraseUpgrading.rewrite(generator: { SystemRandomNumberGenerator() }) { upgrades in
        for upgrade in upgrades {
            log(String(describing: upgrade))
        }
    }
    let sessions = SessionStore(subjects: { id in people.subject(id: id) })
    var generator = SystemRandomNumberGenerator()
    return try await CLISignIn.signIn(
        sources: [PromptedPassword()],
        authenticator: Authenticator(stores: [people], audit: nil, now: { Date() }),
        admission: .anyone, presenter: presenter,
        sessions: sessions, lifetime: 8 * 3600, reresolveEvery: .seconds(300),
        upgrading: upgrading, generator: &generator
    )
}
```

- `CLISignIn.signIn(…upgrading:…)` uses it for the sign-in and hands it to the lease's ``StepUp``.
- ``StepUp`` takes it directly when your app builds one itself.
- In SwiftCLIKitAuthSSH, `SignInGate(…upgrading:…)` uses it for its sources and for each
  session's step-ups, and `ConnectionPassword(authenticator:upgrading:)` for the SSH password.
  A password verified at connect is the gate's sign-in, so give both the same value.

The randomness a replacement digest's salt is drawn from is yours: `generator` is a closure that
makes a generator, as `SignInGate`'s is, and there is no default.

## What your app is told

`outcomes` is called once for each set of credentials that authenticated, with one
`PassphraseUpgrade` per credential, in order:

- `notNeeded`: the digest is current, or the credential isn't a passphrase the store upgrades.
- `needed`: outdated, and you chose to report.
- `upgraded`: replaced.
- `superseded`: the stored digest had already changed. A store that reads its files once answers
  this for an upgraded person until it is rebuilt.
- `busy`: another writer held the store's lock. A later sign-in upgrades.
- `failed`: a write was attempted and didn't happen, with the reason. The old digest still
  verifies.
- `unsupported`: the store neither reports nor upgrades. This package's `SSHKeyStore` answers
  it, as does any store written before SwiftIdentity 0.16.0.

It is not called for a refusal, so a wrong passphrase reports nothing and changes nothing. It is
called before your admission rule, because an upgrade follows proof of the passphrase: a person
your app then refuses was still upgraded.

Everything in an outcome may be logged. It names a subject and two scheme identifiers, never a
passphrase, a salt or a digest.

**No outcome changes a sign-in.** `busy`, `failed` and `unsupported` sign the person in exactly
as ``PassphraseUpgrading/never`` would.

## Before you choose a rewrite

Do these in order.

1. **Put every reader and every administration tool of the verifiers file on SwiftIdentity
   0.16.0 or later.** This must come first. A reader before 0.15.0 doesn't know the scheme an
   upgraded digest is under and refuses the whole verifiers file at startup. An administration
   tool before 0.16.0 takes no lock, so its change and an upgrade can erase each other. Depending
   on this version of this package puts your app on 0.16.0; it says nothing about the other
   programs that share the file.
2. Optionally run with ``PassphraseUpgrading/report(outcomes:)`` first and count the `needed`
   outcomes, to see what a rewrite will do.
3. Choose ``PassphraseUpgrading/rewrite(generator:parameters:outcomes:)``.

Then expect:

- **A new file, `verifiers.lock`,** beside the verifiers file: empty and owner-only. It is the
  lock an upgrade and an administrative change both take. Leave it in place, and add it to
  anything that checks the directory's exact contents.
- **The process that signs people in now writes the verifiers file.** It needs write access to
  the file and its directory. Without it every sign-in still succeeds and each outdated digest is
  reported as `failed`.
- **A one-time throttle reset for each upgraded person.** Failed attempts are counted under a key
  derived from the digest's salt, and the new digest has a new salt, so that person's count
  starts again. It happens only after a correct passphrase, which would have cleared the count
  anyway.
- **One upgrade per person.** The sign-in that upgrades verifies the passphrase a second time and
  derives the new digest; later sign-ins cost what they did.
- **A long-running service should use `ReloadingCredentialStore`**, which sees its own upgrade.
  `FileCredentialStore` reads its files once and answers `superseded` until it is rebuilt.

## Going back

Choosing ``PassphraseUpgrading/never`` or ``PassphraseUpgrading/report(outcomes:)`` again stops
further upgrades at once. It undoes none: an upgraded digest stays upgraded, and keeps verifying
on SwiftIdentity 0.15.0 or later. `verifiers.lock` can stay.

There is no way back to a build on SwiftIdentity before 0.15.0 once any digest has been upgraded,
short of issuing each upgraded person a new passphrase with that older version.

## Without a terminal

An SSH connection password is checked while the client waits, with nobody to ask. Nothing in a
rewrite waits there: the store's lock is tried once, and if it is held the connection is decided
as it would have been and the outcome is `busy`. `outcomes` is awaited before the verdict, so
write a log line in it and return.

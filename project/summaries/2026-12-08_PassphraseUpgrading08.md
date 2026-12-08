# 2026-12-08: 0.8.0, the app chooses whether a stored passphrase digest is upgraded

## What changed
- `Package.swift`: swift-identity `from: "0.16.0"` (was 0.15.0). swift-cli-kit stays `from: "3.0.0"`.
  `Package.resolved`, resolved from the repositories the manifest names with no mirror and no
  local path: swift-identity 0.16.0 (`c863842`); no other pin moved.
- `Sources/SwiftCLIKitAuth/PassphraseUpgrading.swift`, new: `.never` (the default), `.report(outcomes:)`,
  `.rewrite(generator:parameters:outcomes:)`. Its non-public `authentication(for:by:)` is now the
  one place this package asks an `Authenticator`.
- The three call sites of `Authenticator.authentication(for:)` go through it:
  `SignInRun.firstResolving` (`CLISignIn.swift`), `AccessLease.reverify`, `ConnectionPassword.verify`.
- A defaulted `upgrading:` parameter on `CLISignIn.signIn`, `StepUp.init`, `SignInGate.init` and
  both `ConnectionPassword` initialisers. Nothing public was removed; every 0.7.0 call compiles
  unchanged.
- `SSHKeyStore` is untouched: it inherits swift-identity's default answer, `unsupported`.
- Tests: `PassphraseUpgradingTests` (10) and `PassphraseUpgradingSSHTests` (9); a test-support
  target `UpgradeFixtures` holding `identity-0.14.0/`, a directory swift-identity 0.14.0 wrote.
  `IdentityFixture` and `PassphraseStoreFixture` gain `init(over:store:)`.
- Docs: DocC article `UpgradingStoredPassphrases`, README section, guide section, CHANGELOG 0.8.0,
  master plan.

## Decisions
- **A callback, not a return value.** The four entry points return a lease, a session handler, an
  SSH verdict and an `Authentication`. Only a closure reaches the app the same way from all of
  them without changing a signature, so the choice and the closure travel together in one value.
- **Outcomes are reported after authentication and before admission.** swift-identity upgrades
  once every credential has verified; admission is the app's rule and comes later. Holding the
  report back until admission would hide an upgrade that had already been written.
- **Called once per authenticated set of credentials, never for a refusal.**
- **The generator is a closure that makes one**, as `SignInGate` takes for session tokens, called
  once per authentication attempt. No default.
- **Version 0.8.0.** New public API and a higher dependency minimum, nothing removed: a minor.
  0.5.0, 0.6.0 and 0.7.0 were each a minor for a raised minimum alone.

## What was observed
- Red first: with the parameters accepted and ignored, 44 expectations failed across the two new
  suites (24 and 20); the default and wrong-passphrase tests passed, as they should on code that
  asks nothing. After the three call sites were moved: 159 tests pass (113 in 11 suites, 46 in 7),
  Swift 6.4.3, macOS arm64.
- The line a rewrite writes equals the digest swift-identity derives for the same passphrase from
  a generator with the app's seed, so the salt came from the app's generator and nowhere else.

- Quality gate, `--check all --strict --continue-on-failure`, one full run before the commit:
  52 of 52 checkers, no error and no warning, so nothing needed a second pass. The pre-commit hook
  runs the whole gate once more at the commit.

## Not done
- Not tagged, not pushed. Linux and macOS 15 builds not run.
- No test drives a rewrite through a real SSH connection on the wire; the SSH paths are tested at
  `ConnectionPassword.verify` and at the gate's session handler.
- A sign-in presenting two passphrases that both need upgrading would salt both alike, which is
  swift-identity's stated limitation; no source in this package presents two.

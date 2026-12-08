# 2026-12-08: 0.7.0, swift-identity 0.15.0 is the minimum

## What changed
- `Package.swift`: swift-identity `from: "0.15.0"` (was 0.11.0). swift-cli-kit stays `from: "3.0.0"`;
  nothing here needs a later one.
- `Package.resolved`, resolved from the repositories the manifest names, with no mirror and no
  local path: swift-identity 0.15.0 (`608cfe5`), swift-cli-kit 3.0.3 (`730238f`), swift-crypto 5.2.0,
  swift-nio 2.105.3, swift-nio-ssh 0.15.3, swift-collections 1.7.7, swift-asn1 1.7.6, and
  SwiftSecureFileStore 1.0.0, new, through swift-identity.
- `Tests/SwiftCLIKitAuthTests/Support/IdentityFixture.swift` and
  `Tests/SwiftCLIKitAuthSSHTests/PassphraseStoreFixture.swift` wrote passphrase verifiers at
  `PassphraseVerifier.roundFloor`. swift-identity 0.15.0 makes that the decode floor only and
  refuses a write there, so both now name no round count. `IdentityFixture` can also store ada's
  digest under a named scheme.
- `Tests/SwiftCLIKitAuthTests/PassphraseDigestUpgradeTests.swift`, 3 tests: a default digest is
  `pbkdf2-sha512-c1`; a stored `pbkdf2-sha256-c1` digest still signs in; an `Admission.factors`
  rule naming the old scheme alone refuses the new one.
- No library source or public API changed. Nothing in `Sources/` writes a passphrase digest or
  names a round count: the two password paths build a `Passphrase` and pass it to the app's
  `Authenticator`.
- CHANGELOG 0.7.0, README (status, install snippet, "What 0.7 changes"), master plan.

## What was observed
- Before the fixture change, on swift-identity 0.15.0: 29 of 137 tests failed (16 and 13), each
  with `roundsBelowFloor(requested: 210000, floor: 220000)` thrown in fixture setup. That run was
  made earlier in the day in a copy outside the repository, when 0.15.0 was not yet in the
  repository the manifest names.
- At this commit, on the committed pins: 140 tests pass (103 in 10 suites, 37 in 6), Swift 6.4.3,
  macOS arm64.

## Not done
- Not tagged, not pushed. Linux and macOS 15 builds not run.
- `Tests/SwiftCLIKitAuthTests/Fixtures.swift` still labels its canned passphrase factor
  `pbkdf2-sha256-c1`. It is a stand-in table that hashes nothing, and the test reading it checks
  the `pbkdf2` prefix, so no test's meaning depends on it.

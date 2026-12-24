# Session Summary: 1.0.0 release

| Date | Phase | Status |
| :--- | :--- | :--- |
| 2026-12-24 | 1.0: the frozen contract | COMPLETED (stack-map note awaits the owner) |

## 1. Core Objective

Tag `v1.0.0` with the public API of `SwiftCLIKitAuth` and `SwiftCLIKitAuthSSH` frozen on purpose,
so SwiftKeychain can freeze `KeychainTokenCache` (trait `CLIAuth`), the named consumer. Plan: the
1.0 one-pager (local, untracked; `project/plans/completed/OneZeroOnePager.md`). Evidence for
every gate of the release-train bar is in `2026-12-24_SwiftCLIKitAuth_1.0.0.md`, next to this file.

## 2. Design Decisions

- **Decision:** `ConnectionKey.connection` (a `@TaskLocal`) became internal; signed off by the owner.
  - **Rationale:** `SignInGate` is its only legitimate setter. With `SSHClientIdentity` publicly
    constructible, a public task-local let any code name a key the connection never proved it holds.
  - **Alternatives Considered:** keep it public and document "set only by the gate": rejected, a
    1.0 contract would freeze the hole. No consumer used it.
- **Decision:** an `NSLock` box (`Locked`) in test support for Linux.
  - **Rationale:** `OSAllocatedUnfairLock` is in `os`, absent on Linux.
  - **Alternatives Considered:** `Synchronization.Mutex`: needs macOS 15, above the macOS 14
    floor. `NIOLockedValueBox`: not linked by the core test target.
- **Decision (owner, before the session):** keep the test-only swift-nio-ssh dependency (D4);
  its floor is expected to move. Recorded in CHANGELOG and master plan.

## 3. Work Completed

### Verification (no new feature; the RED state was the Linux build)
- [x] Public symbol graph of both products: no 0.x (NIO) type in a public signature (bar rule 6).
- [x] Linux on Starscream (Ubuntu 26.04.1 x86_64, Swift 6.4.3): first run failed in test support
      only; after the fix 159 tests pass, no warnings.
- [x] swift-cli-kit 3.1.2's `SwiftCLIKitSSH` links NIOSSH, so every consumer already resolves it.
- [x] Test count settled: 159 in 18 suites (113 core, 46 SSH); "46" in the 0.8.1/0.8.2 notes was
      the SSH run alone.

### Implementation
- [x] Files created: `Tests/SwiftCLIKitAuthTests/Support/Locked.swift`;
      `project/summaries/2026-12-24_SwiftCLIKitAuth_1.0.0.md` (release record).
- [x] Files modified: `Sources/SwiftCLIKitAuthSSH/SignInGate.swift` (the narrowing),
      `Tests/SwiftCLIKitAuthTests/Support/{ManualClock,IdentityFixture}.swift`.

### Documentation
- [x] CHANGELOG 1.0.0 entry and link references (none existed); README status, "What 1.0 means",
      swift-crypto named, Linux verified; master plan reconciled (stale "tag and push 0.8.0" struck
      through, Technology Stack, 1.0 roadmap section); capability map filled (blank template since
      0.1.0).

### Release
- [x] Owner signed off the frozen list; annotated tag `v1.0.0` at `dc3fbcc`, pushed; `main` at
      `4d20931` before this housekeeping commit. `git ls-remote` confirms both.
- [x] Named consumer: SwiftKeychain resolves 1.0.0 cleanly; `KeychainTokenCache` passes 69 tests
      (all traits) with no code change.

## 4. Mandatory Quality Gate (Zero Tolerance)

`quality-gate --check all` (3.17.0): **PASSED, 53 of 53 checkers, 0 errors, 0 warnings**, on every
commit and push this session (pre-commit and pre-push hooks), under Xcode 27.2 and, after the
switch, Xcode 27.3 beta (27C5020n). One acknowledged finding: the required `// Justification:`
on `Locked`'s `@unchecked Sendable`. No suppression, no exclusion, no `QG_SKIP`.

| Check | Status |
| :--- | :--- |
| **build** (xcode-build) | ✅ |
| **test** | ✅ (159, macOS and Linux) |
| **safety** | ✅ |
| **doc-lint** | ✅ |
| **doc-coverage** | ✅ |

### Failure seen and resolved
- **Which check:** xcode-build, on a docs commit after the tag.
- **Error:** `xcodebuild requires Xcode, but active developer directory '/Library/Developer/CommandLineTools'`.
- **Root cause:** Xcode 27.2 had been moved to the Trash (09:58); not caused by this session.
- **Resolution:** the owner pointed `xcode-select` at the 27.3 beta; the gate passed again.

## 5. Project State Updates

- [x] No active `CURRENT_*` checklist existed; none created (release work followed the one-pager).
- [x] Shipped proposal `2026-10-26_RememberedSignIn.md` moved from `proposals/` to `completed/`
      (shipped in 0.3.0); finished one-pager moved to `completed/` locally (untracked).
- [x] `project/master_plan.md` updated; `project/capability_map.md` filled.

## 6. Next Session Handover (Context Recovery)

### Immediate Starting Point

Nothing is in progress. 1.0.0 is released. Start from `HANDOFF.md` (local) and the release record.

### Pending Tasks

- [ ] Owner: approve the prepared stack-map note diff (release record, "Prepared overlay diff");
      status is already `shipped`; only `note` changes. Not applied.
- [ ] Owner: push SwiftKeychain's repin (committed locally in that repo).
- [ ] Confirm CI on `main` finishes: the push runs were queued; nightly runs fail at the
      workflow's "Checkout corpus" step (a telemetry timeout since 2026-12-18), not at a check.
- [ ] Remove the Linux scratch copy `~/cka-linux-1224` on Starscream (left in place: recursive
      deletes are blocked for this agent).

### Blockers

None for this package.

### Context Loss Warning

> 1.0.0 is a contract: removing or changing anything in the frozen list needs 2.0.0. A
> swift-nio-ssh floor change is planned, not drift (D4): it is test-only. `HANDOFF.md` and the
> one-pager stay untracked: the repository is public.

---

## Metrics

| Metric | Before | After |
|--------|--------|-------|
| Test count | 159 (recorded as 46) | 159, macOS and Linux |
| Platforms verified | macOS | macOS, Linux x86_64 |

---

**AI Model Used:** Claude Opus 5.5

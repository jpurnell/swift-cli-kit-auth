# swift-cli-kit-auth Capability Map

**Purpose:** Scannable inventory of what this project can do — feature areas, key types, external interfaces, and application domains.

**Last reviewed:** 2026-12-24 (1.0.0: first fill; the file was the blank template from 0.1.0 until now). The frozen 1.0 API, symbol by symbol, is in `project/summaries/2026-12-24_SwiftCLIKitAuth_1.0.0.md`.

> **Format reference:** See `development-guidelines/rules/capability_map.md` for field definitions,
> naming conventions, and maintenance rules.

---

## Command-line sign-in

**Key types:** `CLISignIn`, `PromptedPassword`, `PromptedCode`, `DeviceSignIn`, `Together`, `CredentialSource`, `SignInContext`
**Interfaces:** Swift library, product `SwiftCLIKitAuth` (1.0.0, frozen)
**Applications:** `mytool login` with a password, a one-time code, or an OAuth device sign-in the app runs (swift-oauth stays the app's dependency); two factors together.
**Dependencies:** SwiftIdentity 1.x (decides who someone is), SwiftCLIKit 3.x

## Presenting a sign-in

**Key types:** `SignInPresenter`, `TerminalPresenter`, `SignInPrompt`, `SignInError`
**Interfaces:** Swift library, `SwiftCLIKitAuth`
**Applications:** Prompts, masked secrets and Ctrl-C/Escape cancel over any SwiftCLIKit `TerminalBackend`, local or SSH; every refusal reads "Sign-in failed".

## Admission and session lifetime

**Key types:** `Admission`, `AccessLease`, `LeaseEnd`, `StepUp`
**Interfaces:** Swift library, `SwiftCLIKitAuth`
**Applications:** Which proven subjects the app lets in; a session that re-resolves a token on an interval so revocation ends it; step-up re-verification for the same subject.

## Staying signed in between runs

**Key types:** `TokenCache`, `FileTokenCache`, `RememberedToken`
**Interfaces:** Swift library, `SwiftCLIKitAuth`; conformed to by SwiftKeychain's `KeychainTokenCache` (trait `CLIAuth`)
**Applications:** A remembered device token in an owner-only file or the Keychain; forgotten when it stops signing the person in.

## SSH apps with accounts

**Key types:** `SignInGate`, `ConnectionKey`, `SSHKeyStore`, `SSHPublicKeyCredential`, `ConnectionPassword`, `SSHSession.authentication`
**Interfaces:** Swift library, product `SwiftCLIKitAuthSSH` (1.0.0, frozen)
**Applications:** SSH password checked during SSH authentication; a gate that signs each connection in and remembers keys used alongside another sign-in.
**Dependencies:** SwiftCLIKitSSH 3.x, swift-crypto (key fingerprints)

## Upgrading stored passphrase digests

**Key types:** `PassphraseUpgrading` (`never` default, `report`, `rewrite`)
**Interfaces:** `upgrading:` on `CLISignIn.signIn`, `StepUp`, `SignInGate`, `ConnectionPassword`
**Applications:** The app chooses whether an older passphrase digest is reported or rewritten when its owner signs in; nothing changes unless it asks.

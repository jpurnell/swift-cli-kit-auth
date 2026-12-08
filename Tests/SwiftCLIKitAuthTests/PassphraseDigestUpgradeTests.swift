// PassphraseDigestUpgradeTests.swift
// SwiftCLIKitAuthTests
// Created by Justin Purnell on 2026-12-08.

import Testing
import Foundation
import SwiftIdentity
import SwiftCLIKitAuth

/// What an app sees after moving to SwiftIdentity 0.15.0, which writes passphrase digests under
/// `pbkdf2-sha512-c1` and still verifies the `pbkdf2-sha256-c1` ones 0.7.0 to 0.14.0 wrote.
///
/// This package writes no digest; it passes a `Passphrase` to the `Authenticator` and hands the
/// result to the app's `Admission`. So the change reaches an app in one place: the algorithm a
/// verified passphrase factor names, which an `Admission.factors` rule may read.
@Suite("Passphrase digests across the SwiftIdentity 0.15.0 upgrade")
struct PassphraseDigestUpgradeTests {

    @Test("A digest written by default is pbkdf2-sha512-c1, and the factor names it")
    func newDigest() async throws {
        let fixture = try IdentityFixture()
        let admitted = try await fixture.authenticate([IdentityFixture.adaPassphrase])
        #expect(admitted.factors.map(\.algorithm) == ["pbkdf2-sha512-c1"])
    }

    @Test("A digest stored under pbkdf2-sha256-c1 still signs in, and the factor names that scheme")
    func storedDigest() async throws {
        let fixture = try IdentityFixture(adaScheme: PBKDF2SHA256C1())
        let admitted = try await fixture.authenticate([IdentityFixture.adaPassphrase])
        #expect(admitted.subject.id == "ada")
        #expect(admitted.factors.map(\.algorithm) == ["pbkdf2-sha256-c1"])
    }

    @Test("A rule naming pbkdf2-sha256-c1 alone refuses a new digest; one naming both admits either")
    func admissionRules() async throws {
        let new = try await IdentityFixture().authenticate([IdentityFixture.adaPassphrase])
        let stored = try await IdentityFixture(adaScheme: PBKDF2SHA256C1())
            .authenticate([IdentityFixture.adaPassphrase])
        let oldOnly = Admission.factors { $0.algorithm == "pbkdf2-sha256-c1" }
        let both = Admission.factors { ["pbkdf2-sha256-c1", "pbkdf2-sha512-c1"].contains($0.algorithm ?? "") }
        #expect(await oldOnly.admits(stored))
        #expect(await !oldOnly.admits(new))
        #expect(await both.admits(stored))
        #expect(await both.admits(new))
    }
}

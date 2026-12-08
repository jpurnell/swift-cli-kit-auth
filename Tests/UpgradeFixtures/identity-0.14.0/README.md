# A credential directory written by SwiftIdentity 0.14.0

`subjects` and `verifiers` are byte for byte what `IdentityDirectory.issuePassphrase` wrote for
the subject `ada` in SwiftIdentity 0.14.0, at that version's default cost: 600,000 rounds of
PBKDF2-HMAC-SHA256, the scheme `pbkdf2-sha256-c1`. `typed.txt` is the passphrase that run
generated. It was made for this fixture and guards nothing.

Made once, on 2026-12-08, by a scratch package outside this repository whose only dependency was

    .package(url: "https://github.com/jpurnell/swift-identity.git", exact: "0.14.0")

and whose whole program was:

    var generator = SystemRandomNumberGenerator()
    let directory = IdentityDirectory(path: path)
    let issued = try directory.issuePassphrase(for: SubjectSpec(id: "ada", kind: .person), using: &generator)
    try Data(issued.secret.utf8).write(to: URL(fileURLWithPath: path + "/typed.txt"))

The passphrase-upgrade tests copy these files into a fresh private directory and sign in against
the copy, so nothing here is ever written to.

**Do not regenerate them with the SwiftIdentity this package resolves.** Their worth is that an
earlier version wrote them: a digest the code under test produced would only show that it agrees
with itself.

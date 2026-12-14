# Releasing a suite app

One procedure for Quantum Image Studio, Quantum Upscaler, Quantum Music Composer, Quantum Media Encoder and Quantum
Portal. The scripts are the same file in every repository (`scripts/release-guard.sh`, `scripts/sign.sh`).

## Once per Mac

1. **Developer ID certificate.** Xcode › Settings › Accounts › select the personal team › Manage Certificates › `+` ›
   *Developer ID Application*. Check it with `security find-identity -v -p codesigning`: the line reads
   `Developer ID Application: NAME (TEAMID)`.
2. **Notary credentials.** Create an app-specific password at account.apple.com (Sign-In and Security), then run in
   Terminal, answering the prompts yourself:
   `xcrun notarytool store-credentials quantum-notary --apple-id <apple id> --team-id <TEAMID>`
   The password is stored in the login keychain under the profile `quantum-notary`; no script ever sees it.
3. In the shell that builds releases: `export QUANTUM_SIGN_IDENTITY="Developer ID Application: NAME (TEAMID)"`.

## Each release

    make release PRERELEASE=rc.3      # a test version
    make release PRERELEASE=          # a final

`release-guard.sh` refuses unless the kind of release is given, the tree is committed, `../QuantumKit` sits on the tag
written in `QUANTUMKIT_VERSION`, and (for a final) a Developer ID identity is set. With the identity set, `sign.sh` signs
every nested executable and the app with the hardened runtime and a timestamp, submits the app to the notary service,
staples it, builds the disk image, signs, notarizes and staples the image, and asks Gatekeeper (`spctl`) about both.
Without it the build is ad-hoc signed, which only a test version may be.

Then: tag `v<version>[-rc.N]`, push, create the GitHub release with the image (a test version as a pre-release), and for
a new app version update `releases/apps.json` in this repository.

## What the Portal accepts

A Portal signed with a Developer ID installs only apps signed with a Developer ID of the same team and notarized
(`SuiteSignature`): the team is read from the Portal's own signature. A Portal that is not Developer ID signed (every
build before the first notarized one) accepts any valid signature, ad-hoc included.

Consequence for the switch: the first Developer ID Portal must be published together with Developer ID builds of the
four apps, or it would refuse the ad-hoc ones still online.

## Witnessed and not witnessed

- Witnessed 2026-12-14: QME 1.1.0 rc.3 built with `make release`, app and image notarized (Accepted), stapled, and
  accepted by `spctl` (source=Notarized Developer ID). Identity: `Developer ID Application: CORIN ALEXANDRU (J6LR8698CC)`.
- Witnessed 2026-12-14: the first finals (QIS 3.1.0, QU 1.1.0, QMC 1.1.0, QME 1.1.0, Portal 1.0.0) built with
  `make release PRERELEASE=`, notarized, stapled and published together; QIS and QU generated on the GPU from the
  notarized builds (hardened runtime). QMC was not exercised on real work from its notarized build.
- The `notarized` clause of the Portal's requirement against a stapled app, with and without network.
- The MLX engines doing real work under the hardened runtime (no entitlement is declared; none is expected to be needed).

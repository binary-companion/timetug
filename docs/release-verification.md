# Verifying a release

TimeTug releases attach a signed hash manifest and a CycloneDX SBOM. The release workflow is
`.github/workflows/release.yml`, run by GitHub Actions in the `binary-companion/timetug` repository. The workflow
downloads pinned, checksum-verified Syft 1.58.0 to make the SBOM and pinned, checksum-verified cosign 3.1.7 to
sign the manifest.

## Release assets

A stable release has these assets:

- `TimeTug-<version>.dmg` - notarized macOS installer, plus `TimeTug-<version>.dmg.sha256`,
- `TimeTug-<version>.zip` - Sparkle update archive (when the release has a signing key),
- `TimeTug-<version>.sbom.cdx.json` - CycloneDX SBOM of the compiled app bundle and assets,
- `SHA256SUMS` - SHA-256 hashes of every asset above,
- `SHA256SUMS.sigstore.json` - Sigstore bundle that signs `SHA256SUMS`.

An unsigned prerelease has `TimeTug-<version>-unsigned.dmg` and its `.sha256` file instead of the signed DMG
and Sparkle zip. It still has the SBOM and the signed hash manifest.

Beta releases (`beta-<build>` tags) contain the Sparkle update zip, `TimeTug-<version>.sbom.cdx.json`,
`SHA256SUMS` and `SHA256SUMS.sigstore.json`. Beta tags are signed by `.github/workflows/beta.yml` from `master`,
not by `release.yml`; verify them with the same commands using certificate identity
`https://github.com/binary-companion/timetug/.github/workflows/beta.yml@refs/heads/master`.

## 1. Download and check the hashes

```sh
gh release download <tag> --repo binary-companion/timetug \
  --pattern 'TimeTug-*' --pattern 'SHA256SUMS*'
shasum -a 256 -c SHA256SUMS        # macOS
# sha256sum -c SHA256SUMS          # Linux
```

Every file in `SHA256SUMS` must print `OK`. If a file is missing or a hash fails, stop and do not install it.

## 2. Verify the manifest signature and signer identity

The manifest is signed with Sigstore cosign using GitHub Actions keyless OIDC. No long-lived signing key is
stored in the repository. Install cosign from https://docs.sigstore.dev/cosign/system_config/installation/ and
run:

```sh
cosign verify-blob \
  --bundle SHA256SUMS.sigstore.json \
  --certificate-identity-regexp '^https://github\.com/binary-companion/timetug/\.github/workflows/release\.yml@refs/(tags/v[0-9].*|heads/master)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  SHA256SUMS
```

Expected result: `Verified OK`. The certificate identity must be
`https://github.com/binary-companion/timetug/.github/workflows/release.yml@refs/tags/v<version>` for a published
tag (or `...@refs/heads/master` for a manual recovery run from `master`). The issuer must be
`https://token.actions.githubusercontent.com`. The signature is logged in the public Sigstore transparency log.

## 3. Check the macOS signature and notarization

For a stable DMG:

```sh
spctl --assess --type open --context context:primary-signature -v TimeTug-<version>.dmg
codesign --verify --deep --strict --verbose=2 /Volumes/TimeTug/TimeTug.app
```

The DMG must be accepted by Gatekeeper and the app must be signed by Binary Companion LLC (team identifier is
shown by `codesign -dv --verbose=4 /Volumes/TimeTug/TimeTug.app`). The Sparkle zip is additionally signed with
the EdDSA key embedded in the app (`SUPublicEDKey`); Sparkle verifies it automatically. Unsigned prereleases are
not notarized and must not be treated as production builds.

## 4. Inspect the SBOM

```sh
jq '.components | length' TimeTug-<version>.sbom.cdx.json
jq -r '.components[] | "\(.name) \(.version) \(.licenses // "")"' TimeTug-<version>.sbom.cdx.json
```

The SBOM is part of the signed hash manifest, so its integrity is covered by step 1 and its manifest by step 2.

## Release author identity

Expected author: the GitHub Actions workflow `release.yml` in `binary-companion/timetug`, triggered from the
protected `v*` tag or `master`, with approval from the `release` GitHub Environment. The Sigstore certificate
identity and issuer above identify that workflow, not a personal key. The release commit must be on `master`
and the tag commit is checked by `scripts/release/preflight-release.sh` before the build starts.

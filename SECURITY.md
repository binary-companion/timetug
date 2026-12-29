# Security policy

## Reporting a vulnerability
Please report vulnerabilities privately using GitHub's "Report a vulnerability" button on the
[Security tab](https://github.com/binary-companion/timetug/security/advisories/new) (private advisories).
If you cannot use GitHub, email [sobryan@binarycompanion.com](mailto:sobryan@binarycompanion.com).
Do not open a public issue for security problems. You can expect an acknowledgement within a few days.

## In scope
- Handling of calendar data (events, attendees, locations, notes), including anything written to logs or disk
- Opening links found in event text (conference link detection and Join)
- Credentials and tokens for future calendar sources
- The release process and build scripts in this repository

## Supported versions
Only the latest stable release receives security fixes. The support period begins at release and ends when a
newer stable release is published, or 12 months after release if no newer release is published, whichever
comes first. Beta builds are prereleases and are not supported for production use. See [SUPPORT.md](SUPPORT.md).

## Public advisories and vulnerability data
Disclosed vulnerabilities and affected/fixed versions are listed in [docs/security-advisories.md](docs/security-advisories.md)
and published through GitHub Security Advisories. Dependency findings that do not affect TimeTug are recorded
as VEX statements in [docs/vex.md](docs/vex.md). The SCA/SAST and remediation policy is in
[docs/vulnerability-management.md](docs/vulnerability-management.md).

## Release integrity and secrets
Release verification instructions are in [docs/release-verification.md](docs/release-verification.md). Secret
storage, access and rotation are in [docs/secrets-management.md](docs/secrets-management.md). Project roles and
access review are in [GOVERNANCE.md](GOVERNANCE.md).

## Bounty
TimeTug is a volunteer project; there is no bug bounty.

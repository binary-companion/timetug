# Governance

## Roles and responsibilities

| Role | Who | Responsibilities |
|---|---|---|
| Maintainer and project administrator | Scott O'Bryan, Binary Companion LLC (@darkarena1) | Final decisions on releases, security responses, repository settings, access, licensing and roadmap. Approves or rejects pull requests and manages secrets and branch rules. |
| Contributors | Anyone who submits an issue or pull request | Propose focused changes, follow [CONTRIBUTING.md](CONTRIBUTING.md), sign off commits under the DCO, and add tests for behaviour changes. |
| Security reporters | Anyone reporting a vulnerability | Report privately through GitHub Security Advisories or email as described in [SECURITY.md](SECURITY.md). |
| Users | People who install or use TimeTug | Report defects and request features through GitHub Issues. |

TimeTug is a single-maintainer project. The maintainer is responsible for keeping this document, the security
policies and the release process current.

## Access and permission review

- Repository access is granted with the lowest privilege needed for the person's role. Default organization
  permission is read-only, and write, maintain or admin permission is granted only by explicit decision of the
  maintainer.
- Before any collaborator receives escalated permission (write, maintain, admin, access to Actions secrets or
  environment secrets, or approval rights), the maintainer reviews the request, confirms the person's identity
  and association with the project, and records the reason and scope of the access in the repository's access
  history or an internal maintainer log.
- Access is reviewed at least every 12 months, and immediately when a contributor's role ends or a credential
  may have been exposed. Access that is no longer needed is removed promptly.
- Actions secrets are limited to protected GitHub Environments with required reviewers. See
  [docs/secrets-management.md](docs/secrets-management.md).
- Changes to repository rulesets, release signing keys and organization settings require the maintainer and
  are never delegated to untrusted contributors.

## Changes to this policy

The maintainer reviews this document alongside the security policies at least every 12 months and after any
change to repository ownership or team structure.

## Non-author approval

This project has a single maintainer, so non-author approval cannot currently be met: the maintainer bypasses
the one-approval ruleset rule to merge their own work. When a second maintainer joins, that bypass will be
removed and non-author approval will be enforced for every change to the primary branch.

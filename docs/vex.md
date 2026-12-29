# VEX statements

TimeTug uses the OpenVEX format to record dependency vulnerabilities that do not affect the project. The
machine-readable file is [vex.json](../vex.json).

## Policy

- When OSV-Scanner or another scanner reports a vulnerability in a dependency, the maintainer checks whether the
  vulnerable code is reachable in TimeTug's build and runtime.
- If the vulnerable component is not present, not reachable, or mitigated by a control described here, add an
  OpenVEX statement with `status` (`not_affected` or `affected`), `justification`, `impact_statement`, product
  and vulnerability identifiers, and the date.
- A VEX statement does not hide a finding. The finding remains visible in the scanner and the statement must be
  reviewed when the dependency or code changes, or when the scanner updates the vulnerability data.
- Statements are reviewed at least every 12 months and when the dependency is upgraded.

## Current statements

As of 2026-12-29, no OpenVEX statement is required: no non-exploitable dependency vulnerability has been
suppressed. `vex.json` is the current empty statement set. Add future statements to that file and summarize them
in this document.

# Security policy

## Supported release

Only the newest immutable release tag documented in `README.md` is supported.
The installer intentionally pins source revisions and hashes; do not substitute
an unreviewed upstream file after a checksum failure.

## Reporting

Use GitHub's private security-advisory reporting for this repository when
available. Do not open a public issue containing credentials, server access,
database rows, call/session identifiers, recording URLs, or customer data.

## Deployment boundary

This project creates a hardened lab baseline, not a complete production
security program. Before production:

- replace the self-signed certificate with a publicly trusted certificate;
- put recordings behind authenticated authorization and retention controls;
- configure only an approved carrier, number plan, caller-ID policy, and fraud
  controls;
- define backups, restoration tests, monitoring, patching, compliance, and
  high-availability requirements;
- rerun the complete acceptance matrix after every supported upgrade.

Generated access values remain only in root-owned mode-`0600` files on the
target. The project never needs a credential in a GitHub issue, repository
secret, command-line argument, or CI log.

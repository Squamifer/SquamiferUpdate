# Security policy

Squamifer Update can invoke application update mechanisms. Reports involving identity checks, signature validation, downloads, Homebrew command execution or untrusted metadata are especially useful.

Report vulnerabilities through [GitHub's private vulnerability reporting](https://github.com/Squamifer/SquamiferUpdate/security/advisories/new). If that route is unavailable, use the contact information provided on [squamifer.fr](https://squamifer.fr) to arrange a private report. Do not put exploit details, credentials or private user information in a public issue.

Include the affected version, macOS version, reproduction steps using a disposable fixture, impact and any suggested fix. Avoid testing against real third-party apps or another person's system. No response-time or bounty commitment is made.

The current maintenance line is 1.x; earlier development builds should be replaced. **V1 is not Developer ID signed or notarized by Apple.** Its ad hoc signature is not publisher identity verification. Download from the official [GitHub releases](https://github.com/Squamifer/SquamiferUpdate/releases), review signing information and compare the provided SHA-256 checksum.

See [the implementation security policy](docs/SECURITY.md) for provider checks and known boundaries. Generic direct installers, a privileged installation service and automatic installation of this application's own updates are disabled.

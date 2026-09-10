# Security policy

The web controller can discover, pair with, and control Apple TV devices. Pairing credentials are stored locally in `~/.atv_credentials.json`; the selected device is stored in `~/.atv_config.json`.

- The server listens on `127.0.0.1` by default and has no application-level authentication.
- Set `ATV_HOST=0.0.0.0` only on a trusted private network. Never expose the service directly to the internet.
- Protect the credential files with user-only permissions and never add them to Git or a bug report.
- Revoke or re-pair the controller on the Apple TV if credentials may have been exposed.

Please report vulnerabilities privately to the repository owner.

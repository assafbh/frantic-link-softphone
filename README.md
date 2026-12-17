# frantic.link Softphone (Android & iOS)

Branded SIP softphone for **frantic.link** built on [Linphone](https://www.linphone.org/) (GPLv3).

## Overview

- **Android** (`android/`): Branded Linphone Android 6.2.x fork locked to `sip.frantic.link` via `push.frantic.link:5061` (TLS) and Frantic's authorized IPv4 subnets.
- **iOS** (`ios/`): Branded Linphone iOS 6.2.5 fork (`link.frantic.softphone`) with `frantic.link` branding, default SIP domain `sip.frantic.link`, TLS outbound proxy `sip:push.frantic.link:5061;transport=tls`, and automated macOS CI build & TestFlight upload.

## iOS CI / TestFlight Workflow

`.github/workflows/ios-build.yml` builds, archives, signs, and uploads the iOS app to TestFlight on `macos-15` using encrypted GitHub Actions repository secrets (no signing assets or credentials are stored in this repository).

## License

This software is free software licensed under the **GNU General Public License v3.0 (GPLv3)**. See [LICENSE](LICENSE) for full license text.

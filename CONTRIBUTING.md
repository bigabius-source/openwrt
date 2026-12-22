# Contributing to Sulfat Router

Thanks for taking an interest in Sulfat Router. Contributions to Sulfat-specific files are distributed under the repository's GNU GPL-3.0-only license.

## Before opening an issue or pull request

- Search existing issues to avoid duplicates.
- Describe the OpenWrt release, architecture and device.
- Keep reports reproducible and include the exact steps and expected/actual behavior.
- Redact subscription URLs, credentials, access tokens and private network details from logs.

## Pull requests

- Keep changes focused and explain why they are needed.
- Do not silently change installer behavior, firewall rules, routing policy or persistent storage.
- Preserve the separation between ordinary proxy operation and experimental transparent router mode.
- Update documentation when supported platforms, install behavior, dependencies or limitations change.
- Run the repository's GitHub Actions checks and report any tests you could not run on real hardware.

## Hiddify Core

Do not present Hiddify Core as Sulfat's own implementation. Keep upstream attribution, version references, license files and source-availability information accurate. If changing the Core version, update the pinned version, checksum, notices and relevant tests together.

## Scope

The current supported target is OpenWrt 25.12+ x86_64. Changes for other targets should be proposed separately and must not be advertised as supported until tested.

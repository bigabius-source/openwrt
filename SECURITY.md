# Security policy

## Reporting a vulnerability

Please do not publish exploitable details, credentials, subscription links or private logs in a public issue.

Open a private GitHub security advisory for this repository if private vulnerability reporting is available. Otherwise, contact the repository maintainer through the contact method listed on the GitHub profile and include:
- affected Sulfat revision and OpenWrt version;
- impact and conditions required to reproduce;
- a minimal proof of concept, with secrets removed.

## Deployment precautions

Sulfat is experimental. The panel uses HTTPS on the LAN and requires a login as `root` with the router's actual OpenWrt password; passwordless login is not supported. Browser-facing CGI endpoints validate the `rpcd` session server-side, while the private Core relay remains bound to loopback. The installer creates a self-signed certificate, which browsers will warn about until it is trusted. Never expose or forward the panel port to the public internet. Keep router SSH access protected, and redact subscription URLs and authentication data from diagnostic output.

Please allow maintainers reasonable time to investigate and prepare a fix before public disclosure.

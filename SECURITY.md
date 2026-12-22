# Security policy

## Reporting a vulnerability

Please do not publish exploitable details, credentials, subscription links or private logs in a public issue.

Open a private GitHub security advisory for this repository if private vulnerability reporting is available. Otherwise, contact the repository maintainer through the contact method listed on the GitHub profile and include:
- affected Sulfat revision and OpenWrt version;
- impact and conditions required to reproduce;
- a minimal proof of concept, with secrets removed.

## Deployment precautions

Sulfat is experimental. The current panel uses HTTP on the LAN, which does not encrypt credentials or traffic. Never expose the panel port to the public internet. Keep Core control endpoints on loopback, protect router SSH access, and redact subscription URLs and authentication data from diagnostic output.

Please allow maintainers reasonable time to investigate and prepare a fix before public disclosure.

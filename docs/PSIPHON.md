# Psiphon component and maintenance-connectivity notes

## Component identity

Sulfat does not download, install or launch a separate Psiphon executable. The Psiphon tunnel implementation is compiled into the Hiddify Core binary used by Sulfat.

- Host component: [Hiddify Core](https://github.com/hiddify/hiddify-core), integrated release **v6.2.1**.
- Embedded dependency: [Psiphon-Labs/psiphon-tunnel-core](https://github.com/Psiphon-Labs/psiphon-tunnel-core).
- Go module version recorded in Hiddify Core v6.2.1 `go.mod`: `v1.0.11-0.20260202154140-a3384a551c62`.
- Exact upstream source commit: [`a3384a551c6243de67ae4d710ac4b4e80e4101b5`](https://github.com/Psiphon-Labs/psiphon-tunnel-core/commit/a3384a551c6243de67ae4d710ac4b4e80e4101b5).
- License declared by the upstream repository at that revision: **GNU GPL-3.0**.
- License text: [GNU GPL-3.0](../licenses/LICENSE-PSIPHON-TUNNEL-CORE-GPL-3.0.txt).
- Corresponding source: the immutable [source archive for the exact Psiphon commit](https://codeload.github.com/Psiphon-Labs/psiphon-tunnel-core/tar.gz/a3384a551c6243de67ae4d710ac4b4e80e4101b5) is available directly from the upstream repository. The same archive is now published as [a release asset](https://github.com/bigabius-source/openwrt/releases/download/hiddify-core-v6.2.1/psiphon-tunnel-core-a3384a551c6243de67ae4d710ac4b4e80e4101b5-source.tar.gz), together with the GPL-3.0 license and its SHA-256 entry in the [release checksums](https://github.com/bigabius-source/openwrt/releases/download/hiddify-core-v6.2.1/SHA256SUMS).

The module version is a Go pseudo-version identifying a particular source revision; it is not a separate Psiphon desktop/mobile app release number. Sulfat does not modify or rebrand the upstream Psiphon source. The immutable upstream archive and the Sulfat release copy refer to the same pinned source commit.

## Role inside Sulfat

The optional feature is described in the panel as a maintenance-connectivity path. It is intended to help keep access to subscription endpoints and Sulfat-controlled panel/Core update sources when the configured subscription server pool cannot be used.

The automatic watcher:
1. Checks the active subscription server group.
2. After three consecutive failed health checks, switches the existing router-mode runtime to the standalone Psiphon outbound.
3. Continues checking whether the saved subscription pool can be rebuilt.
4. When a saved pool becomes buildable again, starts a short subscription canary. Subscription mode is considered recovered only after two consecutive live Core URL tests report a reachable server; if two canary checks fail, Sulfat returns to standalone Psiphon. A saved profile or successful config build alone is never treated as proof of server availability.

This is not a separate updater and it does not itself download or install Sulfat updates. It supplies an alternate outbound route that may allow the router to reach the project's subscription and update endpoints. While standalone mode is active, proxy-selected TCP traffic in router mode uses the Psiphon outbound; the configured direct-route rules remain in effect. It is not scoped only to updater requests.

The transition reuses Sulfat's existing router-mode lifecycle. The failover script does not edit the router's UCI network configuration or rewrite LAN addressing. The feature is optional and is disabled unless the user enables automatic mode.

## Technical limitations and test status

- Psiphon outbound is **TCP-only**; UDP is not supported by this transport.
- Psiphon may be slower than a user's own subscription servers, and availability is not guaranteed.
- Psiphon maintains its own signed server-list mechanism; this is separate from Sulfat subscription management.
- A successful Core configuration parse/build test does not prove that the external Psiphon service can be reached from every ISP or country.
- The panel updater downloads files from the router itself (using the router's download client). The current CI checks do not prove that these router-originated requests are routed through the Core TUN while standalone Psiphon is active. Treat updater access through this path as an intended use case that still needs a real-router verification, not as a guaranteed behavior.
- The current `tests/psiphon-failover-smoke.sh` check validates shell syntax and the presence of expected state-machine constants, API calls and integration markers; it does not execute the watcher or simulate failover transitions. End-to-end live service availability, failure recovery and long-duration operation on target routers are not certified.

## Licensing, service terms and trademarks

The embedded `psiphon-tunnel-core` source repository declares **GNU GPL version 3.0** at the pinned revision. The corresponding source archive and license text are linked above and included with the Sulfat Core mirror release. Hiddify Core itself remains separately attributed and licensed; see [Hiddify Core details](HIDDIFY-CORE.md) and [third-party notices](../licenses/THIRD-PARTY-NOTICES.md).

**Software license and hosted service terms are different things.** GPL-3.0 governs rights to use, study, modify and redistribute the covered software. It does not grant a right to use Psiphon's hosted network outside the service provider's terms.

Psiphon's [Terms of Service](https://psiphon.ca/en/license) state that the service is intended for individuals and personal use, prohibit reselling or sublicensing access or using the service to provide a service to others, and note that connections from modified or third-party clients may be blocked. The embedded tunnel core is an upstream open-source component, but Sulfat is not an official Psiphon client and is not affiliated with or endorsed by Psiphon. Availability of the Psiphon network through this integration is therefore not guaranteed.

Before enabling the feature, the operator must review the current Psiphon terms, determine whether the intended router/network use is permitted, and comply with the laws and network rules applicable where the device is operated. Nothing in this document is a legal opinion or a guarantee that a particular use is lawful.

Psiphon names and marks belong to their respective owners. They are used here only to identify the upstream component and service. Sulfat does not claim ownership of Psiphon or imply endorsement.

## References

- [Psiphon tunnel core source](https://github.com/Psiphon-Labs/psiphon-tunnel-core)
- [Pinned source commit](https://github.com/Psiphon-Labs/psiphon-tunnel-core/commit/a3384a551c6243de67ae4d710ac4b4e80e4101b5)
- [Psiphon open-source information](https://psiphon.ca/en/open-source.html)
- [Psiphon Terms of Service](https://psiphon.ca/en/license)
- [Hiddify Core v6.2.1](https://github.com/hiddify/hiddify-core/tree/v6.2.1)
- [Hiddify's Psiphon outbound documentation](https://hiddify.com/core/features/protocols/psiphon/)

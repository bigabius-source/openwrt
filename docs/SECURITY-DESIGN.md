# Sulfat Router: Security Architecture and Design Rationale

**Review date:** 24 December 2026  
**Reviewed branch:** `main`  
**Source revision reviewed for the audit:** `7582c0d45a6b620a8f4baa9396a94fcf36d2f744`  
**Project platform:** OpenWrt 25.12+, x86_64  
**Proxy engine:** Hiddify Core v6.2.1  
**Status:** Architectural assessment. This document is not a security certification or a claim that the project is production-ready.

## 1. Purpose and assessment approach

Sulfat is an application for OpenWrt routers, not a conventional server-side web service. It is designed for devices with limited persistent storage, constrained RAM and network conditions that may make component downloads difficult.

Some design choices therefore differ from conventional server deployments. A difference is not automatically a vulnerability. However, hardware constraints do not justify skipping integrity checks, executing unsafe updates or deleting system objects owned by other components.

This document uses three assessment categories:

- **Justified architectural decision** — required by the target platform and supported by a technical rationale.
- **Accepted trade-off** — improves compatibility or reduces resource use but leaves residual risk.
- **Requires remediation or further verification** — the risk is not an unavoidable consequence of the architecture.

## 2. Resource model and RAM-based runtime

The project README gives approximate requirements of **170 MB RAM** during normal operation and **3–5 MB of persistent storage** for panel files and saved application data. These are estimates, not guarantees for every device. Actual usage depends on the number of servers, active connections and routing configuration.

The Hiddify Core binary, panel, working files and logs are placed under `/tmp/sulfat-router`. Persistent data, including the subscription catalog and the panel TLS key, is stored separately under `/etc/sulfat`.

### Why /tmp is used

- The relatively large Core binary and runtime do not permanently consume flash storage.
- Persistent storage remains available for configuration and user data.
- The installer can prepare a staging directory and validate downloads before switching the active runtime.
- Temporary files and logs remain separate from persistent configuration.

This is a deliberate design choice for devices with limited persistent storage and sufficient RAM.

### Why reboot recovery is required

The contents of `/tmp` are cleared on reboot. The Sulfat boot service therefore downloads the installer again and restores the panel and Core. Subscriptions and user settings are read from the persistent `/etc/sulfat` directory.

This does not mean that users should manually reinstall the application after every reboot. It means that the runtime is reconstructed from an external source during startup.

Residual limitations:

- At least one configured download source must be reachable after reboot.
- Recovery takes time and depends on DNS, routing, filtering and GitHub/CDN availability.
- If all sources are unavailable, the panel and Core may not be restored automatically.
- Local SSH access and a manual recovery procedure remain important emergency-access mechanisms.

**Assessment:** A justified architectural decision with an explicit network dependency. It must not be described as an unconditional availability guarantee after reboot.

## 3. Local HTTPS and self-signed certificates

The panel is intended to be accessed from the local network using the router's LAN address. A typical home router does not have its own public domain, public IP address or a straightforward way to obtain a certificate from a public certificate authority.

The installer therefore creates a self-signed certificate and stores it with its private key in Sulfat's persistent directory. Directory permissions are restricted; the private key is assigned mode `0600`.

The certificate generator first attempts to add an IP Subject Alternative Name (SAN) for the LAN IP. If that generation path fails, the code has a fallback that does not explicitly set a SAN. A SAN must therefore not be assumed to exist in every generated certificate; the actual certificate should be inspected.

### What self-signed TLS does and does not provide

HTTPS encrypts the connection. A self-signed certificate is not automatically trusted by browsers and does not, by itself, prove the router's identity to the user. A browser warning is expected until the certificate is installed as trusted or the user explicitly accepts an exception.

Therefore:

- Channel encryption and server identity verification are separate properties.
- The certificate should be checked and trusted only for the expected local device.
- The panel must not be published to the internet, port-forwarded externally or exposed through a public reverse proxy.
- Avoiding browser warnings requires a separate trust model, such as a private CA, a trusted certificate or managed certificate installation.

**Assessment:** A justified choice for a local panel without public PKI, but not equivalent to publicly trusted TLS.

## 4. Subscriptions: IP addresses, HTTP and TLS

Sulfat needs to support subscription sources specified by either a hostname or an IP address. Prohibiting IP-based sources would break legitimate use cases and is not a sound universal security measure.

An IP address does not inherently prevent TLS: a certificate can contain an IP SAN. Problems arise when the certificate does not match the IP, is issued for a different hostname, is self-signed or has an untrusted chain. A server may also depend on a hostname in SNI.

### Observed implementation behavior

The subscription save, update and retrieval handlers first attempt a normal download with TLS verification enabled. If that fails, the code checks whether the host is a literal IPv4 address. Only for that IPv4 case is a retry with `wget --no-check-certificate` provided.

A code comment associates this fallback with IPv4 URLs served using a certificate issued for a hostname. However, `--no-check-certificate` disables certificate verification as a whole; it does not merely bypass hostname matching. The retry therefore does not authenticate the TLS server.

This does not mean that all IP-based sources bypass TLS verification: the normal verified request is attempted first, and the fallback is limited to literal IPv4 addresses. It also does not make the fallback safe: a MITM risk remains when it is used.

Separately, the installer's local HTTPS panel test also uses `--no-check-certificate` because it tests the panel's own self-signed certificate on a local address. That local test must not be confused with downloading an external subscription.

### HTTP

The code accepts `http://` and `https://` URLs. HTTP does not protect subscription contents with TLS, so an intermediary able to modify the traffic may be able to replace the profile.

**Project position:**

- Preserve support for IP-based sources.
- Do not treat the presence of an IP address as a reason to disable TLS verification automatically.
- Do not remove the IPv4 fallback before checking real compatibility cases and client capabilities.
- Clearly identify HTTP and certificate-verification bypass as less secure modes.
- Investigate independent content integrity or signature verification if the source format supports it.
- Verify redirect handling, the final destination address and response content.

**Assessment:** IP support is a justified compatibility requirement. HTTP and the IPv4 fallback without certificate verification are accepted but significant risks that require a separate decision.

## 5. Download integrity and software supply chain

### Hiddify Core

The installer pins an expected SHA-256 value for the Hiddify Core v6.2.1 archive. It obtains the mirror manifest, compares the manifest version and checksum with the pinned values, downloads the archive parts, reconstructs the archive and checks the resulting checksum against the pinned value. It then validates the archive and Core binary.

This is a useful integrity check against the value embedded in the installer.

It does not protect against replacement of the installer itself. If the initial installer is downloaded from a mutable branch and executed as root, a change to that branch could change both the verification logic and the pinned value.

### Bootstrap and recovery

Initial bootstrap and boot recovery obtain `install.sh` through the GitHub Contents API, Raw GitHub and/or jsDelivr. These are alternative delivery routes for the same repository, not independent trust sources.

At the time of the reviewed audit, branch protection was not enabled for `main`. This does not prove that the repository was compromised, but a mutable branch URL is not an immutable trust anchor.

The downloaded installer executes with root privileges. This is a genuine supply-chain risk.

### Panel updates

`update-panel.sh` downloads a set of files into a temporary staging directory, checks that required files exist and are non-empty, runs shell syntax checks and checks for the expected authentication guard in the launcher. The files are then moved into the active runtime.

These measures can detect incomplete downloads and some content errors, but they do not cryptographically authenticate file origin. The complete update set is not verified against a trusted, signed manifest containing SHA-256 hashes.

### Recommended hardening

1. Pin a specific commit SHA for bootstrap and recovery instead of relying only on a mutable branch.
2. Introduce a signed release manifest verified using a public key embedded in an already trusted installation.
3. Verify hashes for every panel file and executable script before activation.
4. Define a safe key-rotation and recovery procedure.
5. Preserve rollback capability without requiring multiple complete runtime copies to coexist on devices with limited RAM/flash.

A hash manifest downloaded from the same mutable source does not, by itself, solve the source-trust problem.

**Assessment:** The pinned Core hash is a useful existing control. Mutable bootstrap and the absence of cryptographic verification for panel updates are real issues, not unavoidable consequences of low-resource hardware.

## 6. Network rules and object ownership

Transparent mode interacts with firewall4/nftables and policy routing. Before startup, the runtime checks for conflicts involving:

- IP rule priorities 9000–9010;
- a fallback rule at priority 32768 using routing table 2022;
- non-empty contents in routing table 2022;
- the nftables table `inet sing-box`;
- the file `/etc/nftables.d/0-sing-box-auto-redirect.nft`.

Temporary rules created in fw4 chains use comments with the `sulfat-runtime-` prefix. Cleanup of those rules takes their comments and handles into account.

However, the Core residual-network-state cleanup removes the `inet sing-box` table, rules with priorities 9000–9010, the priority-32768 rule for table 2022 and routes in table 2022. These operations are based on table names and rule priorities; they do not individually verify that each object belongs to Sulfat.

A preflight conflict check cannot rule out foreign objects being created after the check or by another component.

**This is a real system-object ownership risk.** It cannot be justified solely because the values match Hiddify Core's expected configuration.

Recommended direction:

- Identify ownership using stable attributes, not only numeric priorities.
- Remove only objects created by Sulfat/Core during a controlled run.
- Do not flush a foreign table or rule when ownership has not been established.
- Test restart, crash, stop and recovery scenarios.

A comment in `router-runtime.sh` also refers to Hiddify Core v6.1.1 although the current target is v6.2.1. This is a documentation inconsistency, not a vulnerability by itself.

## 7. Authentication and internal CGI calls

The panel uses the OpenWrt `rpcd` session API and authenticates users through the system root account. The application does not store the router password. Session validation is performed server-side; the cookie uses `HttpOnly`, `Secure` and `SameSite=Strict` attributes.

The Core API and local relay are bound to loopback. This reduces network exposure and separates internal interfaces from the panel's LAN listener.

### Internal exceptions

`auth-guard.sh` allows requests from loopback addresses and calls carrying the environment variable `SULFAT_INTERNAL_ACTION=1`. Code comments state that these exceptions are needed for the private loopback relay/Core and internal boot actions.

This is a trust mechanism between local components, not an alternative browser authentication method.

Some handlers, including `router-mode` and `stop`, also skip the protected-action marker and Origin checks for internal actions. In the current call paths, the boot hook and other CGI handlers pass the variable to local shell processes.

An HTTP header cannot automatically be assumed to become a CGI environment variable with this name; a concrete data-flow path would be required. The mere presence of the variable therefore does not prove remote exploitability. Nevertheless, the trust boundary must be verified.

The following points need confirmation:

- Which processes can set the internal environment variable.
- Which CGI endpoints are reachable through the LAN listener and which are loopback-only.
- Whether an external client can influence CGI environment values.
- Which operations are allowed by each internal exception.
- Whether Origin and protected-action checks cover all browser-originated state-changing requests.

**Assessment:** Internal calls are necessary, but bypasses must be narrow, explicitly constrained and tested. A remote vulnerability is not claimed without a reproducible exploit path.

## 8. Configuration persistence and failure handling

Persistent subscriptions and user settings are stored separately from the runtime. During installation, staging is used and required downloads are validated before the active version is replaced.

Subscription updates use a preservation approach: a failed download or parse of a new profile should not destroy the last working copy.

These mechanisms matter on constrained devices where multiple full runtime copies cannot be stored permanently. However, successful file validation does not guarantee that the complete network configuration will work after a switch. Core startup, transparent-mode recovery, stop and reboot paths require separate tests.

## 9. Threat model

The following model describes trust boundaries and assets Sulfat is expected to protect. It does not mean that every listed attack has been reproduced or is prevented by the current implementation.

| Threat actor or event | Assets to protect | Main attack path | Current position and residual risk |
|---|---|---|---|
| Compromised GitHub account, maintainer account or mutable branch | Integrity of installer, panel, scripts and Core mirror metadata | Replacing files downloaded and executed as root | Mutable bootstrap and the absence of a signed panel manifest remain significant risks (Section 5). |
| Malicious or compromised subscription source | Proxy, routing and DNS settings; connection availability | Profile replacement over HTTP, through an untrusted TLS fallback or via malicious profile parameters | HTTP and the IPv4 certificate-verification bypass can permit content substitution when the delivery channel is attacked. The Core parser is not a publisher-trust system. |
| Compromised proxy server or operator | Confidentiality and integrity of user traffic | Observing traffic after it exits the tunnel, modifying unencrypted traffic or blocking connections | Sulfat cannot guarantee that a selected proxy operator is trustworthy. Application-level end-to-end encryption remains necessary. |
| Local network attacker | Router root access, panel session and configuration integrity | Authentication/CSRF bypass attempts, panel exploitation or interception of local access | The panel uses root authentication and HTTPS, but the self-signed certificate requires deliberate trust. Internal CGI exceptions need further review (Section 7). |
| DNS manipulation or resolver compromise | Correct name resolution and connection destinations | Forged responses, redirection to an impostor server or resolution failure | DNS depends on the Core configuration, upstream and local network environment. Complete protection against DNS manipulation is not claimed; each DNS mode needs separate testing. |
| All proxies unavailable or network path blocked | Internet availability and predictable routing | Loss of both the primary subscription pool and Psiphon fallback | Automatic fallback is not an availability guarantee. Current behavior during total failure has not been verified as fail-closed (Section 10). |
| Psiphon compromise or failure | Integrity and availability of the emergency path, routes and DNS | Untrusted/unavailable fallback outbound, embedded tunnel failure or service manipulation | Sulfat uses Psiphon as an embedded Hiddify Core outbound. The watcher has no separate Psiphon tunnel availability probe, and Sulfat does not control trust in the external service itself. |
| Local process or another root-level package | System firewall objects, policy routing and router configuration | Conflicts with or deletion of nftables/IP rule/route objects | Core state cleanup uses table names and numeric priorities; ownership of each object is not individually confirmed (Section 6). |

### Responsibility boundaries

- Sulfat is responsible for downloading and applying its own files, starting Core, generating runtime configuration and managing temporary network objects that belong to it.
- Hiddify Core implements proxy protocols, TUN and the embedded Psiphon outbound. The presence of a component in the binary does not guarantee external network availability.
- Subscription sources and selected proxy servers are external, untrusted sources of configuration and network service.
- OpenWrt, firewall4, DNS services, the WAN provider and local devices are not fully controlled by Sulfat. Their actual behavior must be tested together.

## 10. Emergency connectivity and Psiphon failover

### Purpose and scope

Psiphon is an optional fallback outbound embedded in the Hiddify Core used by Sulfat. In automatic mode, it is intended to temporarily restore the proxy route when the saved subscription pool is unavailable. It is not a separate Psiphon process, an independent second TUN or a guaranteed recovery channel for the router itself.

In standalone mode, Core builds a configuration with an outbound of type `psiphon` and the tag `Psiphon`. Sulfat checks that Core has included this outbound in the main selector. The same router-mode lifecycle and TUN path are used as for the normal pool. Saved direct-routing rules remain part of the Core configuration. According to the component documentation, Psiphon transport in this integration is TCP-only; UDP is not supported.

### Conditions for entering emergency mode

According to the current `psiphon-failover.sh` implementation:

1. The watcher runs only when `auto` mode is enabled, router mode is active and the Hiddify Core process is considered alive.
2. Subscription-pool checks run approximately every 60 seconds.
3. A check invokes the Core URL test for the `select` group, then reads Core status and counts servers with a positive measured delay within the accepted range.
4. After three consecutive failed checks, and when the 300-second cooldown has expired, the watcher initiates a switch to standalone Psiphon.
5. The transition restarts the shared router-mode lifecycle: it stops the current Core/TUN, cleans up runtime state and starts Core with the Psiphon configuration.

This is a threshold-based availability strategy, not an instant switch. Transition time depends on URL-test duration, Core shutdown, TUN creation and gRPC relay startup.

### Health monitoring and reconnection

The current watcher checks the Core PID/command line and local Core API availability while checking the server pool. However, this is **not equivalent to verifying that the Psiphon tunnel works**:

- The watcher does not perform a separate end-to-end probe through the Psiphon outbound.
- A live Core process does not prove that Psiphon has established a working connection.
- Sulfat does not have a separate Psiphon reconnection loop.
- Reconnection and internal Psiphon behavior are handled by the embedded Hiddify Core component and are not controlled by a dedicated Sulfat watchdog.

If Core remains alive but Psiphon cannot connect, the watcher may remain in standalone mode until the subscription pool recovers. If Core exits, the router watchdog clears network runtime state; the failover watcher also stops after Core is lost. This mechanism does not guarantee automatic Psiphon restart after such a failure.

### Loop prevention and return to subscriptions

The watcher uses these safeguards:

- Three consecutive failed pool checks before switching to Psiphon.
- Two successful checks confirming that the pool can be rebuilt and accepted by Core before attempting to return.
- A 300-second cooldown since the last state change.
- While in standalone mode, pool recovery is checked approximately every 300 seconds.

An important limitation: before returning, the watcher checks whether the saved pool can be rebuilt and Core can construct its configuration. This **does not establish actual server reachability**. After switching back to subscription mode, normal URL tests evaluate availability again; three consecutive failures may trigger another Psiphon transition, subject to the cooldown.

If a transition fails, the code attempts to restore the previous mode and records the reason in state/log. This recovery also depends on Core and TUN starting successfully. Success is not guaranteed if the failure affects Core itself, TUN, firewall or system resources.

### Route cleanup and behavior when Psiphon fails

Both modes use the same TUN and shared cleanup procedure. When router mode stops or restarts, the watchdog removes temporary fw4 accept rules carrying Sulfat comments and invokes Core network-state cleanup for IPv4 and IPv6: the `inet sing-box` table, IP rules with priorities 9000–9010, the fallback rule at priority 32768/table 2022 and routes in table 2022.

This is not a separate “Psiphon route cleanup”: Sulfat does not create a dedicated Psiphon routing table. The procedure cleans up shared Core/TUN objects. The previously described risk remains: some objects are removed by number/name without individually confirming ownership. Repeated hands-on deployment and runtime testing has been performed on the target OpenWrt router; this assessment must be read together with the observed failure behavior recorded in Section 11.

If Psiphon fails while Core remains alive, Sulfat does not switch traffic into a separate safe blocking mode and does not guarantee automatic fallback to WAN or subscriptions. If Core exits, the runtime watchdog clears TUN rules and tables. No separate Sulfat kill switch was identified that would guarantee blocking direct LAN egress after this cleanup.

**Observed failure behavior:** During real-router testing, when both the subscription servers and the Psiphon fallback are unavailable, traffic is observed to leave directly through the normal WAN path. This is an observed **fail-open** outcome for that tested scenario, not merely a theoretical possibility. The implementation does not provide a fail-closed guarantee for total proxy-path failure. The exact behavior of other failure combinations still depends on firewall forwarding, IPv4/IPv6, DNS and router configuration and should not be generalized beyond the scenarios actually exercised.

Cleanup is explicitly performed for both IPv4 and IPv6. This alone does not prove that leaks are impossible. LAN-client packets must be checked during Core shutdown, TUN disappearance, failed Psiphon startup, mode transitions and DNS failure. DNS behavior also cannot be summarized as a single guarantee: it depends on the DNS routes and upstreams configured in Core and on what remains active in OpenWrt after the process stops.

## 11. Security validation and test evidence

This section distinguishes automated source checks, tests using mocked system commands and repeated hands-on tests on the actual OpenWrt router. The project has undergone many installation, update, startup, routing, failover and recovery test cycles on the device. Those real-device tests are valid dynamic testing; the limitation of the audit record is that not every run has a preserved, timestamped test report with correlated logs and packet captures. A successful static smoke test is not a substitute for dynamic evidence, but it is also not the only testing performed.

### Existing automated checks

| Check | What it actually tests | Result based on the source | What it does not prove |
|---|---|---|---|
| `tests/psiphon-failover-smoke.sh` | Shell syntax and the presence of expected constants, API calls, integration markers and UI conditions using `grep` | A static check; it does not run the watcher or simulate transitions | Correct timing, transitions, reconnections or Psiphon availability |
| `tests/router-runtime-smoke.sh` | Runs `router-runtime.sh` with fake `ip`/`nft` commands and checks preflight, temporary-rule creation/removal and cleanup calls | Tests shell logic in an isolated mock environment | Real kernel routing, fw4, leaks, DNS or WAN behavior |
| CI shell syntax checks | Syntax of selected shell files | Confirms syntax only for the files checked | Logic security or runtime behavior |
| Review of `psiphon-failover.sh`, `router-mode` and `router-runtime.sh` | Compares the intended design with implemented conditions and commands | Source review was performed for branch `main` at revision `7582c0d45a6b620a8f4baa9396a94fcf36d2f744` | Does not replace test execution or device testing |

### Dynamic test log

The following records distinguish established operator observations from details that still need a more formal evidence package. The project has been repeatedly installed, updated and exercised on a real OpenWrt router; the exact total number of test runs was not tracked and must not be represented as zero.

| Date | Firmware/device | Scenario | Observed result | Evidence status |
|---|---|---|---|---|
| Repeated tests; exact run dates/count not recorded | OpenWrt 25.12.x, x86_64 — target router | Repeated installation, update, startup and runtime test cycles | The application was repeatedly deployed and exercised on the physical router; these were real device tests, not only CI or mocked tests | Operator-confirmed testing; individual run logs are not consolidated here |
| Repeated tests; exact run dates/count not recorded | Same | Subscription servers unavailable and Psiphon fallback unavailable | Traffic goes directly through the normal WAN path | **Observed fail-open behavior** for this combined-failure scenario; packet-capture bundle and timestamped run report are not attached to this document |
| Not separately recorded | Same | Psiphon unavailable while Core remains alive | The watcher has no separate end-to-end Psiphon probe; behavior must not be inferred from Core process health alone | Implementation limitation confirmed by source review; scenario-specific packet evidence not recorded here |
| Not separately recorded | Same | IPv4, IPv6 and DNS behavior across every Core/Psiphon failure combination | The combined-failure observation above does not establish every protocol/failure permutation | Additional scenario-specific evidence required before making broader claims |
| Repeated testing reported; individual runs not catalogued | Same | Installation/update/reboot and recovery workflows | Repeated hands-on validation has taken place during development | Exact run-by-run results and logs are not consolidated in this audit document |

For each future test, record the exact OpenWrt and kernel versions, architecture and device model, Sulfat version/commit, DNS and routing modes, test-pool composition without secrets, start/end times, Core and watcher logs, `ip rule`, IPv4/IPv6 route tables, nftables snapshots and LAN/WAN packet captures. Subscription URLs, keys, passwords and public IP addresses the operator does not wish to disclose must be removed or masked.

### Network-policy acceptance criteria

Before claiming fail-closed behavior or absence of leaks, verify on a real device:

1. IPv4 TCP and UDP during Core shutdown, TUN disappearance and failed Psiphon startup.
2. IPv6 TCP and UDP in the same scenarios; specifically check for bypass of IPv4-only rules.
3. DNS requests from LAN clients and the router before, during and after transitions; check for an unintended WAN resolver.
4. RU direct routes and user-defined direct rules; they must not unexpectedly enter Psiphon or change direction.
5. Repeated transitions and prolonged failure of both paths, without restart loops, stale rules or uncontrolled direct egress.

The combined subscription-server plus Psiphon outage is already known to fail open, as recorded above. For other permutations, use **not separately verified** where no scenario-specific result has been recorded; do not erase or discount the substantial real-router testing already performed.

## 12. Audit findings summary

| Area | Technical position | Assessment |
|---|---|---|
| Runtime in `/tmp` | Saves persistent storage; settings are stored separately | Justified decision |
| Reboot recovery | Required because `/tmp` is cleared | Justified decision with network dependency |
| Self-signed HTTPS | Local panel without public PKI | Justified decision with a trust limitation |
| IP-based subscriptions | Required for compatibility | Preserve support |
| HTTP subscriptions | No transport-level TLS protection | Accepted risk |
| IPv4 fallback using `--no-check-certificate` | Supports some sources but disables certificate verification entirely | Requires hardening/restriction |
| Bootstrap from a mutable branch | Executes mutable code as root | Supply-chain issue |
| Panel update without a signed manifest | File size and syntax do not authenticate origin | Integrity issue |
| Cleanup by rule priority/table | Does not confirm ownership of each object | Requires remediation |
| Internal CGI exceptions | Needed for local calls | Trust boundaries require testing |
| Psiphon failover | Shared Core/TUN lifecycle; three failed pool checks; 300-second cooldown | No separate verification of actual Psiphon availability |
| Return from Psiphon | Two pool-build checks, followed by live URL tests after switching | Configuration build does not prove server reachability |
| Core/Psiphon failure | Watchdog clears Core/TUN state | Fail-closed behavior and absence of leaks are unverified |
| Threat model | Assets, threat actors and trust boundaries are identified | Not proof that attacks are prevented |
| Security validation | Repeated real-router installation and runtime testing has been performed; static CI and ip/nft mock tests also exist | Test-run evidence is not fully consolidated; total proxy-path failure is observed to fail open |
| Core v6.1.1 comment | Outdated description | Documentation defect |

## 13. Recommended work priorities

### Priority 1 — Failure policy and leak prevention

- Explicitly choose and document fail-open or fail-closed behavior for IPv4, IPv6 and DNS.
- If fail-closed is required, design and test a kill switch that remains effective when Core stops and TUN disappears.
- Capture WAN/LAN traffic during Core, Psiphon and total-path failures.
- Do not claim that leaks are impossible until these tests pass.

### Priority 2 — Psiphon fallback health monitoring

- Add a real availability check through Psiphon, not just a Core PID check.
- Define behavior when Core is alive but Psiphon is not working.
- Define bounded retry/restart behavior and loop prevention.
- Verify actual subscription-server reachability before returning from standalone mode, rather than checking only whether a configuration can be built.
- Verify network-object cleanup after every successful and failed transition.

### Priority 3 — Network-object ownership

- Define reliable ownership markers for nftables, IP rules and routes.
- Remove only Sulfat/Core-owned objects.
- Test crash, stop and restart scenarios for IPv4 and IPv6.

### Priority 4 — Software supply chain

- Pin the bootstrap commit.
- Add a signed manifest.
- Verify panel files and executable scripts before activation.
- Define trusted-key rotation.

### Priority 5 — Subscriptions and TLS

- Preserve IP-address support.
- Investigate TLS failures for IPv4 URLs.
- Prefer certificate verification using a correct IP SAN or trusted CA where possible.
- Make any certificate-verification bypass explicit and narrowly scoped.
- Warn separately about HTTP.
- Verify redirects, destination addresses and response contents.

### Priority 6 — CGI and internal trust

- Map the calling processes.
- Minimize internal exceptions.
- Verify loopback handling and the CGI environment.
- Add negative tests for external requests.

### Priority 7 — Dynamic validation

- Test Core, Psiphon and total-path failures on the target router.
- Record IPv4/IPv6/DNS packet captures, logs and route tables.
- Preserve firmware version, Sulfat commit, scenario, expected result and observed result.
- Keep static CI checks distinct from real-device tests.

## 14. Conclusion

Sulfat uses a RAM-based runtime, automatic recovery, local self-signed HTTPS and IP-based subscription support for specific operational reasons related to OpenWrt deployment.

These choices must be evaluated in the context of the target hardware and network environment. They do not remove the need for a secure software supply chain, update-integrity verification, precise ownership of system network objects or a strict trust boundary between browser-facing and privileged internal calls.

At this stage, Sulfat should be described as **a project with a documented security model, identified risks and a defined remediation plan**. This describes the maturity of the security process; it is not a claim that the application has been proven secure.

The project goal is to preserve compatibility and functionality on target routers while addressing real risks without unnecessarily dismantling the architecture. Conclusions about fail-open/fail-closed behavior, DNS and leaks must distinguish observed router behavior from untested permutations. Real-router testing has been performed repeatedly; the known combined outage of subscription servers and Psiphon results in direct WAN egress. Remaining work is to consolidate the historical test evidence and cover any unrecorded IPv4, IPv6 and DNS permutations—not to begin device testing from scratch.

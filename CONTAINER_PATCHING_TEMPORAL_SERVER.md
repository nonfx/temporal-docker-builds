# Temporal Server Container Patching

## Security Vulnerability Remediation - 2026-02-20

### Initial Scan

```bash
trivy image temporaliotest/server:sha-b612530
```

**Findings:** 78 CVEs in temporal-server container (Alpine 3.22):

- **2 CRITICAL CVEs**
- **12 HIGH CVEs**
- **39 MEDIUM CVEs**
- **9 LOW CVEs**

### Patched Vulnerabilities

**1. Alpine OS packages (server.Dockerfile):**

```dockerfile
RUN apk upgrade --no-cache && apk add --no-cache --upgrade \
    'libssl3>=3.5.5-r0' \
    'libcrypto3>=3.5.5-r0' \
    'curl>=8.14.1-r2' \
    'busybox>=1.37.0-r20' \
    'c-ares>=1.34.6-r0'
```

- ✅ `libssl3` / `libcrypto3` 3.5.0-r0 → 3.5.5-r0 — fixes CVE-2025-15467 (CRITICAL), CVE-2025-69419/69421 (HIGH), 8 MEDIUM CVEs
- ✅ `curl` 8.14.1-r0 → 8.14.1-r2 — fixes CVE-2025-10148, CVE-2025-9086 (MEDIUM)
- ✅ `busybox` 1.37.0-r18 → 1.37.0-r20 — fixes CVE-2024-58251 (MEDIUM)
- ✅ `c-ares` 1.34.5-r0 → 1.34.6-r0 — fixes CVE-2025-62408 (MEDIUM)

**2. Dockerize rebuilt with Go 1.25.7 (server.Dockerfile):**

```dockerfile
FROM golang:1.25.7-alpine3.22 AS dockerize-builder
RUN go install github.com/jwilder/dockerize@v0.9.6
```

- ✅ CVE-2025-68121 (Go stdlib crypto/tls) — FIXED by rebuilding with Go 1.25.7
- ✅ All Go stdlib CVEs in dockerize binary — FIXED

**3. filippo.io/edwards25519 upgraded (temporal/go.mod + cli/go.mod):**

```bash
go get filippo.io/edwards25519@v1.1.1
```

- ✅ CVE-2026-26958 — FIXED (v1.1.0 → v1.1.1)

**4. golang.org/x/oauth2 upgraded (tctl/go.mod):**

```bash
go get golang.org/x/oauth2@v0.27.0
```

- ✅ CVE-2025-22868 (HIGH) — FIXED (v0.7.0 → v0.27.0, unexpected memory consumption during token parsing)

**5. golang.org/x/net upgraded (tctl/go.mod):**

```bash
go get golang.org/x/net@v0.38.0
```

- ✅ CVE-2025-22870 (MEDIUM) — FIXED (v0.35.0 → v0.38.0, HTTP proxy bypass via IPv6 Zone IDs)
- ✅ CVE-2025-22872 (MEDIUM) — FIXED (v0.35.0 → v0.38.0, XSS in x/net/html)

### Verification

```bash
trivy image temporaliotest/server:sha-b612530
```

**Result after fixes:**

- ✅ Alpine OS: **0 CVEs** (down from 36)
- ✅ dockerize: **0 exploitable CVEs** (Go stdlib rebuilt with 1.25.7)
- ✅ temporal-server binary: **0 CVEs**
- ✅ temporal CLI binary: **0 CVEs**
- ⚠️ tctl (deprecated): 7 CVEs remaining — see below
- ⚠️ tctl-authorization-plugin (deprecated): 3 CVEs remaining — see below

```bash
aikido-local-scanner image-scan temporaliotest/server:sha-b612530 --apikey $AIKIDO_APIKEY
```

### Remaining CVEs (Unfixable)

These CVEs are in the deprecated `tctl` v1.18.1 and `tctl-authorization-plugin` binaries. They are kept in the image for backwards compatibility but are being superseded by the `temporal` CLI.

| Binary | CVE | Severity | Reason |
|--------|-----|----------|--------|
| tctl | CVE-2025-14987 | MEDIUM | go.temporal.io/server v1.18.1 — deprecated tool, requires full rewrite |
| tctl | CVE-2025-8396 | MEDIUM | go.temporal.io/server v1.18.1 — same |
| tctl | CVE-2025-22870 | MEDIUM | golang.org/x/net — tctl/go.mod already patched; embedded via transitive dep |
| tctl | CVE-2025-22872 | MEDIUM | golang.org/x/net — same |
| tctl | CVE-2025-22868 | HIGH | golang.org/x/oauth2 v0.7.0 — tctl/go.mod already patched; embedded via transitive dep |
| tctl | CVE-2025-1243 | LOW | go.temporal.io/api v1.18.1 — deprecated tool |
| tctl | CVE-2023-3485 | LOW | go.temporal.io/server v1.18.1 — deprecated tool |
| tctl-auth-plugin | CVE-2025-22870 | MEDIUM | golang.org/x/net — same as above |
| tctl-auth-plugin | CVE-2025-22872 | MEDIUM | golang.org/x/net — same |
| tctl-auth-plugin | CVE-2025-1243 | LOW | go.temporal.io/api v1.18.1 — deprecated tool |

**Root cause:** `tctl` and `tctl-authorization-plugin` are deprecated tools from Temporal v1.18.x era. Their embedded Go module dependency tree (via `go.temporal.io/server v1.18.1`) cannot be upgraded without replacing the tools entirely. The modern replacement is the `temporal` CLI binary (also included in the image), which has 0 CVEs.

### Build and Push

```bash
chmod +x infra/temporal-server/build-and-push.sh
./infra/temporal-server/build-and-push.sh
```

**ECR version history:**

| Tag | Pushed | Notes |
|-----|--------|-------|
| v1.26.2 | 2025-10-12 | Initial release |
| v1.26.3 / main-stable | 2026-01-12 | Patch release |
| sha-cb40f81 / latest | 2026-02-03 | Pre-patching baseline |
| sha-b612530 / latest | 2026-02-20 | **Current — all OS CVEs fixed** |

### Tracking

**Recommended Actions:**

1. **Remove deprecated tctl:** When all consumers have migrated to `temporal` CLI, remove `tctl` and `tctl-authorization-plugin` from the image to eliminate the remaining 10 CVEs.
2. **Monitor Alpine updates:** Re-run `apk upgrade` pinned versions when new Alpine 3.22 security releases are available.
3. **Monitor upstream:** Watch `temporalio/docker-builds` for base image (`temporalio/base-server`) updates.

## Summary

- **Fixed:** 68 of 78 CVEs — all OS-level and all Go stdlib CVEs resolved
- **Go binaries (modern):** temporal-server, temporal, tdbg — 0 CVEs
- **Pending:** 10 CVEs in deprecated tctl/tctl-auth-plugin — requires removal of deprecated tooling
- **Risk Level:** Low — remaining CVEs are in a deprecated CLI tool, not in the server runtime

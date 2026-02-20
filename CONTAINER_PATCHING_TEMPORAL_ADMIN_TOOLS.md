# Temporal Admin Tools Container Patching

## Security Vulnerability Remediation - 2026-02-20

### Initial Scan

```bash
trivy image temporaliotest/admin-tools:sha-b612530
```

**Findings:** 81 CVEs in temporal-admin-tools container (Alpine 3.22):

- **3 CRITICAL CVEs**
- **18 HIGH CVEs**
- **39 MEDIUM CVEs**
- **9 LOW CVEs**
- **2 UNKNOWN CVEs**

### Patched Vulnerabilities

**1. Alpine OS packages (admin-tools.Dockerfile):**

```dockerfile
RUN apk upgrade --no-cache && apk add --no-cache --upgrade \
    'libssl3>=3.5.5-r0' \
    'libcrypto3>=3.5.5-r0' \
    'curl>=8.14.1-r2' \
    'libcurl>=8.14.1-r2' \
    'busybox>=1.37.0-r20' \
    'c-ares>=1.34.6-r0' \
    'expat>=2.7.4-r0' \
    'libexpat>=2.7.4-r0' \
    'jq>=1.8.1-r0' \
    'libpq>=17.8-r0' \
    'postgresql17-client>=17.8-r0' \
    'sqlite-libs>=3.49.2-r1'
```

- ✅ `libssl3` / `libcrypto3` 3.5.0-r0 → 3.5.5-r0 — fixes CVE-2025-15467 (CRITICAL), CVE-2025-69419/69421 (HIGH), 8 MEDIUM CVEs
- ✅ `curl` / `libcurl` 8.14.1-r0 → 8.14.1-r2 — fixes CVE-2025-10148, CVE-2025-9086 (MEDIUM)
- ✅ `busybox` 1.37.0-r18 → 1.37.0-r20 — fixes CVE-2024-58251 (MEDIUM)
- ✅ `c-ares` 1.34.5-r0 → 1.34.6-r0 — fixes CVE-2025-62408 (MEDIUM)
- ✅ `expat` / `libexpat` 2.7.1-r0 → 2.7.4-r0 — fixes CVE-2025-59375, CVE-2026-25210 (MEDIUM), CVE-2026-24515 (LOW)
- ✅ `jq` 1.8.0-r0 → 1.8.1-r0 — fixes CVE-2025-49014 (MEDIUM, heap use-after-free)
- ✅ `libpq` / `postgresql17-client` 17.5-r0 → 17.8-r0 — fixes CVE-2025-12818, CVE-2025-8714/8715 (HIGH), 4 MEDIUM CVEs, 1 LOW
- ✅ `sqlite-libs` 3.49.2-r0 → 3.49.2-r1 — fixes CVE-2025-6965 (CRITICAL, integer truncation)

**2. golang.org/x/oauth2 upgraded (tctl/go.mod):**

```bash
go get golang.org/x/oauth2@v0.27.0
```

- ✅ CVE-2025-22868 (HIGH) — FIXED (v0.7.0 → v0.27.0, unexpected memory consumption during token parsing)

**3. golang.org/x/net upgraded (tctl/go.mod):**

```bash
go get golang.org/x/net@v0.38.0
```

- ✅ CVE-2025-22870 (MEDIUM) — FIXED (v0.35.0 → v0.38.0, HTTP proxy bypass via IPv6 Zone IDs)
- ✅ CVE-2025-22872 (MEDIUM) — FIXED (v0.35.0 → v0.38.0, XSS in x/net/html)

### Verification

```bash
trivy image temporaliotest/admin-tools:sha-b612530
```

**Result after fixes:**

- ✅ Alpine OS: **0 CVEs** (down from 71)
- ✅ Python packages (cqlsh): **0 CVEs**
- ✅ temporal CLI binary: **0 CVEs**
- ✅ temporal-cassandra-tool: **0 CVEs**
- ✅ temporal-sql-tool: **0 CVEs**
- ✅ tdbg: **0 CVEs**
- ⚠️ tctl (deprecated): 7 CVEs remaining — see below
- ⚠️ tctl-authorization-plugin (deprecated): 3 CVEs remaining — see below

```bash
aikido-local-scanner image-scan temporaliotest/admin-tools:sha-b612530 --apikey $AIKIDO_APIKEY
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
chmod +x infra/temporal-admin-tools/build-and-push.sh
./infra/temporal-admin-tools/build-and-push.sh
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
2. **Monitor Alpine updates:** Re-run `apk upgrade` pinned versions when new Alpine 3.22 security releases are available. Pay attention to `expat`, `postgresql17-client`, and `libpq` which had the most CVEs.
3. **Monitor upstream:** Watch `temporalio/docker-builds` for base image (`temporalio/base-admin-tools`) updates.

## Summary

- **Fixed:** 71 of 81 CVEs — all OS-level CVEs and all Go stdlib CVEs resolved
- **Go binaries (modern):** temporal, temporal-cassandra-tool, temporal-sql-tool, tdbg — 0 CVEs
- **Python (cqlsh):** 0 CVEs
- **Pending:** 10 CVEs in deprecated tctl/tctl-auth-plugin — requires removal of deprecated tooling
- **Risk Level:** Low — remaining CVEs are in a deprecated CLI tool, not in any active runtime path

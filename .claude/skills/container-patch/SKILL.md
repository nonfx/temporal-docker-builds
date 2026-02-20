---
name: container-patch
description: Patch Temporal Docker images for CVE remediation. Covers release branch setup, Alpine OS fixes, Go module upgrades, binary rebuilds, Trivy/Aikido scanning, and ECR push.
allowed-tools: Read, Edit, Write, Bash, Glob, Grep
---

## Temporal Container Patching Workflow

1. Check out latest release branch and init submodules
2. Build images locally
3. Run Trivy scan — fix Alpine OS CVEs in Dockerfile
4. Run Aikido scan — fix Go module CVEs in submodules
5. Rebuild binaries and images
6. Push to ECR via build scripts
7. Update patching documentation

## Dockerfiles

```text
server.Dockerfile          # temporal-server image
admin-tools.Dockerfile     # temporal-admin-tools image
```

## Step 1: Branch Setup

```bash
# List release branches and check out the latest stable
git branch -r | grep 'release/v' | sort -V | tail -5

git checkout release/v{X.Y.z}
git submodule update --init --recursive
```

## Step 2: Build Locally

```bash
# Build single arch for scanning (faster)
docker buildx build --platform linux/arm64 \
  --build-arg BASE_SERVER_IMAGE=temporalio/base-server:... \
  -t temporalio/server:scan -f server.Dockerfile . --load

docker buildx build --platform linux/arm64 \
  --build-arg BASE_ADMIN_TOOLS_IMAGE=temporalio/admin-tools:... \
  -t temporalio/admin-tools:scan -f admin-tools.Dockerfile . --load
```

Base image ARG values are in `docker-bake.hcl`.

## Step 3: Trivy Scan (Alpine OS CVEs)

```bash
trivy image --severity HIGH,CRITICAL temporalio/server:scan
trivy image --severity HIGH,CRITICAL temporalio/admin-tools:scan
```

**Fix pattern** — add an `apk upgrade` block after the `FROM` line in the Dockerfile:

```dockerfile
RUN apk upgrade --no-cache && apk add --no-cache --upgrade \
    'libssl3>=X.Y.Z-rN' \
    'libcrypto3>=X.Y.Z-rN' \
    'curl>=X.Y.Z-rN' \
    'libcurl>=X.Y.Z-rN'
```

Use `>=` constraints so the build picks up patched versions available in Alpine repos.

Rebuild and re-scan to verify 0 HIGH/CRITICAL remain.

## Step 4: Aikido Scan (Go Module CVEs)

```bash
aikido-local-scanner image-scan temporalio/server:scan --apikey $AIKIDO_APIKEY
aikido-local-scanner image-scan temporalio/admin-tools:scan --apikey $AIKIDO_APIKEY
```

CVEs in Go binaries (especially `tctl` — deprecated, no upstream fix) require manual module upgrades.

**Fix pattern** — upgrade affected module in the relevant submodule:

```bash
cd tctl    # or temporal/, cli/
go get golang.org/x/net@latest
go get golang.org/x/oauth2@latest
go mod tidy
```

Repeat for each submodule reporting CVEs.

## Step 5: Rebuild Binaries and Images

```bash
# Rebuild Go binaries for both arches
GOTOOLCHAIN=go1.25.7 GOFLAGS=-mod=mod make bins

# Rebuild Docker images to pick up patched binaries
docker buildx build --platform linux/arm64 \
  -t temporalio/server:scan -f server.Dockerfile . --load
```

Re-run Trivy and Aikido scans to confirm all fixable CVEs are resolved.

## Step 6: Push to ECR

Use the build scripts at repo root. Update version tags before running:

```bash
# In build-and-push-server.sh and build-and-push-admin-tools.sh:
TEMPORAL_VERSION="v{X.Y.Z}"    # increment patch from latest ECR tag
LOCAL_SHA_TAG="sha-{7-char}"   # git rev-parse --short HEAD of temporal submodule
```

Check latest ECR tag before incrementing:

```bash
aws ecr describe-images \
  --repository-name temporal-server \
  --region ap-southeast-1 \
  --query 'sort_by(imageDetails,&imagePushedAt)[-5:].imageTags' \
  --output json
```

Then run:

```bash
bash build-and-push-server.sh
bash build-and-push-admin-tools.sh
```

Scripts handle ECR login, multi-arch build (`linux/amd64` + `linux/arm64`), push, and manifest inspect.

## Step 7: Update Documentation

Update `CONTAINER_PATCHING_TEMPORAL_SERVER.md` and `CONTAINER_PATCHING_TEMPORAL_ADMIN_TOOLS.md` at repo root:

- Add a new entry in the ECR version history table
- List CVEs patched and fix method (Alpine apk / Go module upgrade)
- Note any CVEs that remain (e.g., deprecated tctl binaries with no upstream fix)

## Key Notes

- `GOTOOLCHAIN=go1.25.7` is required — temporal submodule requires Go 1.25.7 but tctl/cli declare lower versions
- `--push` is required for multi-arch; `--load` only supports single platform
- tctl CVEs: upstream is deprecated, fix by upgrading `go.mod` deps directly in the submodule
- After Go module changes, always rebuild all binaries before rebuilding Docker images
- `bake-server-ecr-override.hcl` / `bake-admin-tools-ecr-override.hcl` inject ECR tags without modifying `docker-bake.hcl`

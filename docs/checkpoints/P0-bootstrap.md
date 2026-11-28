# P0 bootstrap checkpoint — 2026-11-25

Status: in progress; repository initialization and local acceptance pending.

## Observed preflight results (operator-provided)

- Oracle Linux 9.9 on WSL2, AMD64; 32 logical CPUs and 31 GiB RAM.
- Git 2.52.0, Make 4.3, GCC 11.5.0, uv 0.13.10, Python 3.12.16.
- Docker Desktop 4.82.0, Engine 29.6.1, Buildx 0.35.0, BuildKit 0.31.1; working `default` Unix socket context. Windows `desktop-linux` named-pipe context is not usable from Linux and is not required.
- AMD64 execution passed. ARM64 initially failed with exec format error; registration of `qemu-aarch64` via binfmt resolved it. ARM64 execution, build and image metadata verification passed. Registration persistence across restarts remains unverified.
- AWS CLI 2.34.14; STS authentication succeeded. In `us-east-1`, Nova Lite availability/entitlement/authorization returned available/authorized, Runtime list returned 0, evaluator list returned 32, and ECR list returned 0. Actual inference and write permissions are unverified. Counts are point-in-time observations, not assertions about all regions.
- Region `us-east-1`, USD 20 planning budget, private GitHub repository, main branch, Apache-2.0 and English docs approved.

## Acceptance remaining

- [ ] Run `uv sync --locked` on the reference environment.
- [ ] Run `make check` and `make preflight` successfully.
- [ ] Review and commit bootstrap files on `main`.
- [ ] Create the private GitHub repository and push when ready (no public publication).

No paid cloud changes or inference performed in P0. No budget alert resources configured yet. Terraform, Trivy and Gitleaks are deferred. Confirm GitHub protections, model invocation and AWS write permissions before relevant later phases. Do not report P0 completed until the local checks and initial commit are observed.

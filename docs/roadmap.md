# Implementation roadmap

Baseline v1.0 — 2026-11-25. Initial planning estimate: 25–40 focused hours; actual effort may differ. Each phase closes with an acceptance checkpoint and a Git commit. Do not claim completion without evidence.

| Phase | Deliverable | Acceptance checkpoint |
| --- | --- | --- |
| P0 | Prerequisites, repository, ADR, cost plan | Tooling and read-only AWS availability verified; region/budget approved; local repository checks and initial commit |
| P1 | LangGraph agent, fixtures, mock/real adapter, HTTP adapter | Local unit and contract tests; real tool-call path when authorized |
| P2 | Docker and GitHub Actions | AMD64/ARM64 build/smoke evidence, security checks and blocked negative test |
| P3 | AWS bootstrap, ECR, OIDC, roles | Reviewed Terraform plan, immutable image/digest and permission tests |
| P4 | Runtime versioning and staging | Real invocation, recorded version, pinned named endpoints |
| P5 | Evaluations and security gates | Passed and rejected candidate, sanitized evidence bound to exact version; managed integration verified or marked incomplete |
| P6 | Git promotion, reconciliation and rollback | Approved promotion, rejected release leaves production unchanged, rollback and drift/idempotency checks |
| P7 | Observability, cleanup, final review | Reproducible demo, runbooks, cost audit and safe cleanup |

## Final evidence

- Real Bedrock-backed tool use with synthetic data and no production access.
- Immutable ARM64 image, SemVer/SHA tags, digest, SBOM and versioned release manifest.
- Functional, prompt-injection, PII and tool authorization evaluation against staging; mandatory cases execute, missing evidence fails closed. Initial functional target >=90%, zero observed critical security failures; 20 functional, 10 injection, 10 PII cases plus tool authorization checks, subject to reviewed baseline calibration.
- Negative demonstrations: blocked scan, failed evaluation leaves production unchanged, tampered metadata refused, approved promotion and rollback.
- Verified IAM/OIDC boundaries, observability, cost audit and reproducible cleanup.
- English architecture, threat model, runbook and demo documentation.

# ADR-001: Platform architecture and release strategy

- Date: 2026-11-25
- Status: Accepted for the P0 baseline; implementation assumptions require validation.

## Context

The lab must demonstrate an end-to-end agent delivery workflow, with conventional DevSecOps controls and behavior-based security evaluation. Cloud spending is limited to an approved USD 20 planning budget for the lab, not an AWS-enforced hard cap. The repository starts private on GitHub, uses `main`, English documentation, and Apache-2.0 licensing.

## Decision

Use Python 3.12 and uv, LangGraph with a real Bedrock-backed model adapter and a deterministic mock adapter, synthetic read-only infrastructure tools, and an HTTP container contract. Use GitHub Actions and Docker Buildx, with local AMD64 execution and ARM64 release artifacts. Prefer native CI ARM64 execution where practical; local QEMU is sufficient for development smoke tests, not performance evidence.

Use private ECR with immutable SemVer and full Git SHA tags. Build once and promote the verified image. Use the AWS region `us-east-1` and initially target `amazon.nova-lite-v1:0` (read-only availability verified; actual inference pending).

Use one AgentCore Runtime and two explicitly version-pinned named endpoints, `staging` and `production`. Do not direct production-designated traffic to `DEFAULT`, which tracks the latest version. Promote only after a trusted evaluation gate and a reviewed desired-state change. Preserve prior version/image evidence for rollback. Serialize release operations and verify actual endpoint state after each change.

Terraform owns stable infrastructure where supported; release scripts own release-specific mutable Runtime/endpoint state. Validate API and provider support before implementation; avoid dual ownership. Use temporary credentials and GitHub OIDC, with separate publisher, staging, production and runtime roles where supported by IAM.

## Alternatives considered

- Kubernetes-hosted agent: useful elsewhere, but does not demonstrate AgentCore Runtime versioning.
- Separate runtimes/accounts: stronger isolation; defer unless IAM tests show the single-runtime design cannot separate release authority adequately.
- Rebuild for production: rejected because it breaks artifact identity between evaluation and promotion.
- Long-lived CI access keys: rejected in favor of scoped temporary OIDC credentials.
- Fully managed evaluations only: rejected; deterministic security assertions remain mandatory alongside managed evaluations.

## Consequences and validation

Single-runtime endpoints are release channels, not full isolation. Verify IAM negative tests, API digest URI support, OCI index compatibility, endpoint version pinning, GitHub protection availability, and managed evaluation prerequisites. If digest URIs are unsupported, use immutable SHA tags and independently verify digests. Document limitations or supersede this ADR if the design changes; do not silently rewrite the baseline.

No paid resources are created in P0. Before paid actions, review cost drivers, bounded requests, cleanup and budget alerts; alerts are not spending enforcement.

# Target architecture

This is a planned design, not an as-built diagram.

```mermaid
flowchart TD
    A[Pull request] --> B[Tests and security scans without AWS credentials]
    B --> C[Trusted release build: AMD64 and ARM64]
    C --> D[Scan ARM64 image and generate SBOM]
    D --> E[Immutable ECR image and digest]
    E --> F[Register AgentCore Runtime version]
    F --> G[Pin staging endpoint]
    G --> H[Smoke and behavioral evaluations]
    H --> I{All mandatory gates passed?}
    I -->|No| J[Record rejection; production unchanged]
    I -->|Yes| K[Release record and promotion PR]
    K --> L[Approved Git desired state]
    L --> M[Reconcile production endpoint]
    M --> N[Verify version and smoke test]
    N --> O[Recorded rollback if required]
```

## Agent contract

The infrastructure support agent will use synthetic fixtures and an allowlist of read-only tools, including `get_service_status` and `lookup_runbook`. No shell execution, arbitrary network access, production credentials or real PII. The target Runtime HTTP contract uses port 8080, `GET /ping` and `POST /invocations`. The exact contract and dependencies will be verified at implementation time.

## Release invariants

- Bind evidence to Git commit, ECR digest, Runtime version, model, prompt, tool schema, policy and evaluation dataset.
- Fail closed on missing, invalid or failing evidence. No production promotion through `DEFAULT`.
- Verify live endpoint version and invoke after promotion. Retain rollback images and versions; do not rebuild to roll back.
- Protect production authority separately from candidate authority; verify actual IAM behavior.
- Keep raw prompts and sensitive traces out of public artifacts. Synthetic canaries do not prove general PII protection.

## Cost and boundaries

The approved AWS planning budget is USD 20 in `us-east-1`. Prefer bounded consumption-based invocations and minimal logging; no NAT gateway or always-on resources by default. Review actual costs before paid phases. Budget alerts can lag and are not a hard cap. Delete only identified project resources after explicit review and retain sanitized evidence.

## References

- [Runtime HTTP contract](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-http-protocol-contract.html)
- [Runtime versioning](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agent-runtime-versioning.html)
- [Dataset evaluations](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/dataset-evaluations.html)
- [AgentCore pricing](https://aws.amazon.com/bedrock/agentcore/pricing/)
- [ECR tag immutability](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-tag-mutability.html)
- [GitHub OIDC for AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws)

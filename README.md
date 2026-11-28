# Agentic AI Delivery Platform

A production-oriented engineering lab for delivering containerized AI agents to AWS Bedrock AgentCore Runtime. The focus is on reproducible builds, security and behavioral evaluation gates, immutable release evidence, Git-controlled promotion, and rollback.

**Status:** P0 bootstrap. No agent, pipeline, or cloud deployment exists yet. The production endpoint in the target design is a simulated release channel, not a commercial production service.

## Target design

A LangGraph infrastructure support agent uses synthetic data and read-only tools. GitHub Actions builds and tests AMD64 and ARM64 images; an immutable ARM64 release is stored in ECR, registered in AgentCore Runtime, evaluated through a pinned staging endpoint, and promoted through reviewed Git desired state to a pinned production endpoint. The same artifact is promoted without rebuilding.

## Getting started (P0)

Run from a Linux shell. The reference developer environment is Oracle Linux 9.9 on WSL2 with Docker Desktop, Git, Make, uv, Python 3.12.16, and AWS CLI v2. Docker must use Linux containers. Terraform and scanners are introduced in later phases.

```bash
uv sync --locked
make check
make preflight
```

Optional explicit checks:

```bash
make preflight-containers  # may pull Alpine and run transient local containers
make preflight-aws         # read-only AWS API checks, no model invocation
```

The AWS target is `us-east-1`; the local CLI profile defaults to `agentic-lab`. Override the profile with `AWS_PROFILE=your-profile make preflight-aws`. Do not commit credentials, raw logs, or Terraform state. This repository does not provision anything in P0.

## Documentation

- [Architecture](docs/architecture.md)
- [ADR-001: Platform architecture](docs/adr/0001-platform-architecture.md)
- [Roadmap and acceptance criteria](docs/roadmap.md)
- [P0 checkpoint](docs/checkpoints/P0-bootstrap.md)

## License

Apache License 2.0; see [LICENSE](LICENSE).

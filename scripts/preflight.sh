#!/usr/bin/env bash
# P0 checks: no installs, privileged operations, inference, or cloud mutations.
set -uo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." || exit 1

failures=0
check() {
    local label=$1
    shift
    printf '\n=== %s ===\n' "$label"
    if "$@"; then
        printf '[PASS] %s\n' "$label"
    else
        printf '[FAIL] %s\n' "$label" >&2
        failures=$((failures + 1))
    fi
}
optional() {
    if command -v "$1" >/dev/null 2>&1; then
        printf '[INFO] %s: installed\n' "$1"
    else
        printf '[INFO] %s: deferred/not installed\n' "$1"
    fi
}
python_check() {
    uv run --locked --offline --no-sync python -c 'import sys; print(sys.version); sys.exit(sys.version_info[:2] != (3, 12))'
}
architecture_check() {
    local arch=$1 expected=$2 actual
    actual=$(docker run --rm --platform "linux/$arch" alpine:3.22 uname -m) || return 1
    printf '%s\n' "$actual"
    [[ "$actual" == "$expected" ]]
}
aws_read() {
    # Suppress raw AWS errors: they may include account IDs or ARNs.
    # Re-run the failing AWS command locally for detailed troubleshooting.
    AWS_PAGER='' AWS_CLI_AUTO_PROMPT=off aws --profile "${AWS_PROFILE:-agentic-lab}" \
        --region us-east-1 --cli-connect-timeout 5 --cli-read-timeout 20 "$@" 2>/dev/null
}
aws_identity() {
    aws_read sts get-caller-identity >/dev/null && printf 'Authentication: OK\n'
}
aws_model() {
    local actual
    actual=$(aws_read bedrock get-foundation-model-availability \
        --model-id amazon.nova-lite-v1:0 \
        --query '[agreementAvailability.status,authorizationStatus,entitlementAvailability,regionAvailability]' \
        --output text) || return 1
    printf '%s\n' "$actual"
    [[ "$actual" == $'AVAILABLE\tAUTHORIZED\tAVAILABLE\tAVAILABLE' ]]
}
case "${1:-local}" in
    local)
        printf 'Host: %s / %s\n' "$(uname -s)" "$(uname -m)"
        check Git git --version
        check Make make --version
        check uv uv --version
        check 'Project Python (run make sync first)' python_check
        check Docker docker version --format '{{.Server.Version}}'
        check Buildx docker buildx version
        check 'Active builder' docker buildx inspect
        check 'AWS CLI' aws --version
        for tool in terraform gh trivy gitleaks; do optional "$tool"; done
        ;;
    --containers)
        check 'AMD64 execution' architecture_check amd64 x86_64
        check 'ARM64 execution' architecture_check arm64 aarch64
        ;;
    --aws)
        check 'AWS authentication' aws_identity
        if (( failures == 0 )); then
            check 'Nova Lite availability' aws_model
            check 'AgentCore runtimes' aws_read bedrock-agentcore-control list-agent-runtimes --query 'length(agentRuntimes)' --output json
            check 'AgentCore evaluators' aws_read bedrock-agentcore-control list-evaluators --query 'length(evaluators)' --output json
            check 'ECR repositories' aws_read ecr describe-repositories --query 'length(repositories)' --output json
        fi
        if (( failures != 0 )); then
            printf 'AWS error details suppressed; investigate locally without sharing identifiers.\n' >&2
        fi
        ;;
    *) printf 'Usage: %s [--containers|--aws]\n' "$0" >&2; exit 2 ;;
esac
printf '\nPreflight failures: %d\n' "$failures"
(( failures == 0 ))

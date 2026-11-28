.DEFAULT_GOAL := help
.PHONY: help sync check preflight preflight-containers preflight-aws

help:
	@printf '%s\n' 'sync                 Synchronize locked Python environment' 'check                Check shell syntax, lock consistency and Python metadata' 'preflight            Validate local tools (no network requests intended)' 'preflight-containers Validate AMD64/ARM64 execution (may pull images)' 'preflight-aws        Read-only AWS checks (no inference or provisioning)'

sync:
	uv sync --locked

check:
	bash -n scripts/preflight.sh
	uv lock --check --offline
	uv run --locked --offline python -c 'import sys, tomllib; assert sys.version_info[:2] == (3, 12); p = tomllib.load(open("pyproject.toml", "rb")); assert p["project"]["name"] == "agentic-ai-delivery-platform"; print("Bootstrap metadata: OK")'

preflight:
	bash scripts/preflight.sh

preflight-containers:
	bash scripts/preflight.sh --containers

preflight-aws:
	bash scripts/preflight.sh --aws

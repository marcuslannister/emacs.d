#!/bin/sh -e
# Run the startup smoke test and all tests/*.el ERT suites in parallel.
# Pass --startup-only to run only the startup smoke test.
cd "$(dirname "$0")"
exec python3 -B tests/runner.py "$@"

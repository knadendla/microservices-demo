#!/usr/bin/env bash
# Unit tests for one component, run by the end-to-end app flow before its image is built.
#   .github/scripts/unit-tests.sh <component>
# Exits non-zero when the tests fail, which stops the pipeline before anything is built.
# Writes one line for the run summary to $GITHUB_STEP_SUMMARY (when set).
set -euo pipefail
component="${1:?component}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
summary() { echo "- \`$component\`: $1" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; echo "$component: $1"; }

case "$component" in
  checkoutservice|frontend|productcatalogservice|shippingservice)
    (cd "$root/src/$component" && go test ./...)
    summary "Go unit tests passed" ;;
  cartservice)
    (cd "$root/src/cartservice" && dotnet test tests/)
    summary ".NET unit tests passed" ;;
  *)
    summary "no unit tests in the repository" ;;
esac

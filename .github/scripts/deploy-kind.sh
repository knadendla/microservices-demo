#!/usr/bin/env bash
# Deploys Online Boutique into the kind cluster of the current job, for the end-to-end app flow's test
# gates while Torque is not connected (kind_deploy_script in end-to-end-app-flow.yaml).
#
# Uses this repo's helm-chart/ with every service at the version the flow picked: the branch build for
# changed services, :baseline for the rest. The images are public in GHCR, so the cluster pulls them
# itself. The load generator is left out (it only adds load), and the frontend gets a NodePort so the
# runner and the test containers can reach it.
#
# Environment (set by the flow):
#   VARIANT           branch (this run's versions, from TAGS) or baseline (every service at :baseline)
#   IMAGE_REPOSITORY  ghcr.io/<owner>/<repo>
#   TAGS              JSON object, image -> tag, e.g. {"frontend":"b42-1a2b3c4","adservice":"baseline",...}
#   KIND_CLUSTER      kind cluster name (default kind)
#
# Logs go to stderr; the last line on stdout is the store's URL.

set -euo pipefail

: "${IMAGE_REPOSITORY:?}"
VARIANT="${VARIANT:-branch}"
[ -n "${TAGS:-}" ] || TAGS="{}"
cluster="${KIND_CLUSTER:-kind}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
node_port=30000

log() { echo "$@" >&2; }

# helm-chart/values.yaml key of each service
declare -A key=(
  [adservice]=adService [cartservice]=cartService [checkoutservice]=checkoutService
  [currencyservice]=currencyService [emailservice]=emailService [frontend]=frontend
  [loadgenerator]=loadGenerator [paymentservice]=paymentService
  [productcatalogservice]=productCatalogService [recommendationservice]=recommendationService
  [shippingservice]=shippingService
)

args=(--set "images.repository=$IMAGE_REPOSITORY" --set frontend.externalService=false
      --set loadGenerator.create=false)
while read -r name _paths image _input; do
  [[ -z "${name:-}" || "$name" == \#* ]] && continue
  if [ "$VARIANT" = baseline ]; then
    tag=baseline
  else
    tag=$(jq -r --arg i "$image" '.[$i] // "baseline"' <<< "$TAGS")
  fi
  log "$name: $IMAGE_REPOSITORY/$image:$tag"
  args+=(--set "${key[$name]}.imageTag=$tag")
done < "$root/.github/scripts/components.txt"

log "Deploying helm-chart/"
helm upgrade --install onlineboutique "$root/helm-chart" "${args[@]}" --wait --timeout 10m >&2

# The frontend on a fixed NodePort of the control-plane container, reachable from the runner and from
# containers on the kind network
kubectl expose deployment frontend --name frontend-kind --type NodePort --port 80 --target-port 8080 \
  --dry-run=client -o json \
  | jq --argjson p "$node_port" '.spec.ports[0].nodePort = $p' | kubectl apply -f - >&2
ip=$(docker inspect -f '{{with index .NetworkSettings.Networks "kind"}}{{.IPAddress}}{{end}}' "${cluster}-control-plane")
url="http://$ip:$node_port"
for _ in $(seq 1 60); do
  curl -fsS -o /dev/null "$url/" && break
  sleep 5
done
curl -fsS -o /dev/null "$url/" || { log "The store does not answer at $url"; exit 1; }
log "Store is up at $url"
echo "$url"

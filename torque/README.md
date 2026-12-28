# Torque blueprint and end-to-end flow

`blueprints/microservices-demo.yaml` is a [Quali Torque](https://docs.qtorque.io)
blueprint that deploys Online Boutique into its own Kubernetes namespace.
`.github/workflows/end-to-end-app-flow.yaml` (which calls the shared `knadendla/my-release-workflows/.github/workflows/app-flow.yml`) uses it to test pull requests against
a real running environment.

## Blueprint flow

Every microservice is a separate Helm release of `helm-chart/` (starting from
`torque/values/none.yaml`, where every service is disabled), deployed in
call-graph order. Services with no dependencies deploy in parallel:

```text
prepare --+-- productcatalogservice --+-- recommendationservice --+
          +-- currencyservice --------+                           |
          +-- shippingservice --------+                           |
          +-- emailservice -----------+-- checkoutservice --------+-- frontend --+-- loadgenerator
          +-- paymentservice ---------+                           |              +-- smoke
          +-- cartservice + redis ----+                           |
          +-- adservice ------------------------------------------+
```

Every service has its own `<service>_tag` input; an empty value falls back to
`image_tag`. The chart reads it as `<service>.imageTag`. Because each service is
its own grain, a Torque environment update can change one service's tag and
redeploy only that service.

## The end-to-end app flow

`.github/workflows/end-to-end-app-flow.yaml` (**End-to-end app flow** in the Actions tab) runs on every push to
`demo-baseline-v1` and every pull request. It holds only this app's settings and calls the shared
flow that every app repo uses,
[`my-release-workflows/.github/workflows/app-flow.yml`](https://github.com/knadendla/my-release-workflows/blob/main/.github/workflows/app-flow.yml).
**How the flow works** (stages, automatic merge or approval hold, CVE gate, Linear check, every
setting) **is in [`my-release-workflows/docs/app-flow.md`](https://github.com/knadendla/my-release-workflows/blob/main/docs/app-flow.md).**

## What is specific to this app

| Where | What |
| --- | --- |
| `.github/scripts/components.txt` | the services the flow builds, scans and deploys |
| `.github/scripts/unit-tests.sh` | unit tests per service (`cartservice` gets .NET set up by the flow) |
| `blueprints/microservices-demo.yaml` | the Torque blueprint above; it loads `torque/values/` and `torque/scripts/get-service-url.sh` |
| `env_prefix: boutique` | Torque environments are named `boutique-<build>-<variant>` |
| `image_template` | images are `ghcr.io/knadendla/microservices-demo/<service>:<tag>` |
| `build_context_overrides` | `cartservice` builds from `src/cartservice/src`, every other service from `src/<service>` |
| `shared_tag_input: image_tag` | the blueprint's `image_tag` input gets the shared tag |

## One-time setup for Torque

- In Torque, connect this repository to a space under **Automation > Repositories** with the name
  `microservices-demo`, and make sure a Kubernetes agent is attached to the space.
- In GitHub, set secret `TORQUE_TOKEN` and variables `TORQUE_SPACE` and `TORQUE_AGENT`. Until then
  Launch and Test are placeholders and pull requests wait for approval on `merge-approval`.
- Optional security gates: `CVE_FAIL_SEVERITY` (e.g. `CRITICAL,HIGH`) with `CVE_FAIL_MODE`, and
  `LINEAR_MAX_OPEN`; see the shared docs.

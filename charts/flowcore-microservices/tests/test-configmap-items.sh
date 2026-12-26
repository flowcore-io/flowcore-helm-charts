#!/usr/bin/env bash
set -euo pipefail
chart_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
render() {
  helm template volume-contract "$chart_dir" --show-only templates/deployments.yaml \
    --set deployments.service.enabled=true \
    --set-string deployments.service.deployment.image=test-image \
    --set-string deployments.service.deployment.tag=1.0.0 \
    --set deployments.service.volumes.trust.type=configMap \
    --set deployments.service.volumes.trust.mountPath=/run/trust "$@"
}
defaults=$(render)
[[ "$defaults" != *"readOnly:"* && "$defaults" != *"items:"* ]]
[[ "$defaults" == "$(render --set deployments.service.volumes.trust.readOnly=false)" ]]
configured=$(render --values - <<'VALUES'
deployments:
  service:
    volumes:
      trust:
        readOnly: true
        items:
          - key: root
            path: ca.crt
VALUES
)
[[ "$configured" == *$'mountPath: /run/trust\n              readOnly: true'* ]]
[[ "$configured" == *$'name: trust\n            items:\n              - key: root\n                path: ca.crt'* ]]

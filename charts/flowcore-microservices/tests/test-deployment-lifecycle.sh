#!/usr/bin/env bash

set -euo pipefail

chart_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT

render() {
  helm template lifecycle-contract "$chart_dir" \
    --show-only templates/deployments.yaml \
    --set deployments.service.enabled=true \
    --set-string deployments.service.deployment.image=test-image \
    --set-string deployments.service.deployment.tag=1.0.0 \
    --set deployments.service.deployment.maxSurge=1 \
    --set deployments.service.deployment.maxUnavailable=0 \
    "$@"
}

# Captured before adding optional lifecycle support. Compare the entire manifest,
# including whitespace, so omitted fields cannot change existing deployments.
render > "$test_dir/default.yaml"
diff -u "$chart_dir/tests/fixtures/lifecycle-default-deployment.yaml" "$test_dir/default.yaml"
if grep -Eq '^ *(minReadySeconds|terminationGracePeriodSeconds|lifecycle|startupProbe):' "$test_dir/default.yaml"; then
  printf 'Unset lifecycle fields must not render null or empty keys\n' >&2
  exit 1
fi

render --values - > "$test_dir/null.yaml" <<'VALUES'
deployments:
  service:
    deployment:
      minReadySeconds: null
      terminationGracePeriodSeconds: null
    lifecycle: null
    startupProbe: null
VALUES
diff -u "$test_dir/default.yaml" "$test_dir/null.yaml"

render --values - > "$test_dir/empty.yaml" <<'VALUES'
deployments:
  service:
    lifecycle: {}
    startupProbe: {}
VALUES
diff -u "$test_dir/default.yaml" "$test_dir/empty.yaml"
printf 'flowcore-microservices lifecycle omitted/null/empty compatibility passed\n'

cat > "$test_dir/configured-values.yaml" <<'VALUES'
deployments:
  service:
    deployment:
      minReadySeconds: 10
      terminationGracePeriodSeconds: 60
    lifecycle:
      preStop:
        exec:
          command: ["/bin/sh", "-c", "sleep 10"]
    startupProbe:
      httpGet:
        path: /health/startup
        port: 3000
      periodSeconds: 5
      failureThreshold: 30
VALUES

# Helm parses the rendered YAML. An exact fixture comparison also checks field
# placement and preserves the existing readiness/liveness probes and resources.
render --values "$test_dir/configured-values.yaml" > "$test_dir/configured.yaml"
diff -u "$chart_dir/tests/fixtures/lifecycle-configured-deployment.yaml" "$test_dir/configured.yaml"
printf 'flowcore-microservices lifecycle configured manifest contract passed\n'

render --values "$test_dir/configured-values.yaml" \
  --set deployments.service.deployment.minReadySeconds=0 \
  --set deployments.service.deployment.terminationGracePeriodSeconds=0 \
  > "$test_dir/zero.yaml"
sed -e 's/minReadySeconds: 10/minReadySeconds: 0/' \
    -e 's/terminationGracePeriodSeconds: 60/terminationGracePeriodSeconds: 0/' \
  "$chart_dir/tests/fixtures/lifecycle-configured-deployment.yaml" > "$test_dir/expected-zero.yaml"
diff -u "$test_dir/expected-zero.yaml" "$test_dir/zero.yaml"
printf 'flowcore-microservices lifecycle explicit zero contract passed\n'

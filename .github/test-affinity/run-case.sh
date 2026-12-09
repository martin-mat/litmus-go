#!/usr/bin/env bash
# Usage: run-case.sh <engine-name> <fault>
# Runs the fault against nginx in demo with the branch's image, expects
# verdict Pass, and checks the helper: node affinity on the target's node,
# the NoSchedule toleration, and scheduled onto that node.
set -euo pipefail
name=$1 fault=$2
node=$(kubectl -n demo get pod -l app=nginx -o jsonpath='{.items[0].spec.nodeName}')
before=$(kubectl -n demo get pods -o name | grep -- "-helper-" || true)
case $fault in
  pod-network-latency) extra='            - {name: NETWORK_LATENCY, value: "2000"}
            - {name: NETWORK_INTERFACE, value: eth0}' ;;
  pod-memory-hog) extra='            - {name: MEMORY_CONSUMPTION, value: "100"}' ;;
esac
kubectl apply -f - <<YAML
apiVersion: litmuschaos.io/v1alpha1
kind: ChaosEngine
metadata:
  name: $name
  namespace: demo
spec:
  engineState: active
  annotationCheck: "false"
  appinfo: {appns: demo, applabel: app=nginx, appkind: deployment}
  chaosServiceAccount: $fault-sa
  jobCleanUpPolicy: retain
  experiments:
    - name: $fault
      spec:
        components:
          env:
            - {name: TOTAL_CHAOS_DURATION, value: "30"}
            - {name: CONTAINER_RUNTIME, value: containerd}
            - {name: SOCKET_PATH, value: /run/containerd/containerd.sock}
            - {name: LIB_IMAGE, value: "$IMAGE"}
            - {name: LIB_IMAGE_PULL_POLICY, value: IfNotPresent}
$extra
YAML
v=""
for i in $(seq 1 60); do
  v=$(kubectl -n demo get chaosresult "$name-$fault" -o jsonpath='{.status.experimentStatus.verdict}' 2>/dev/null || true)
  [ -n "$v" ] && [ "$v" != "Awaited" ] && break
  sleep 10
done
echo "== $name: verdict ${v:-none}"
kubectl -n demo get chaosresult "$name-$fault" -o jsonpath='{.status.experimentStatus}{"\n"}' || true
helper=$(comm -13 <(echo "$before" | sort) <(kubectl -n demo get pods -o name | grep -- "-helper-" | sort) | head -1)
echo "== helper: ${helper:-none}, target node: $node"
if [ -n "$helper" ]; then
  kubectl -n demo get "$helper" -o jsonpath='affinity: {.spec.affinity}{"\n"}tolerations: {.spec.tolerations}{"\n"}scheduled on: {.spec.nodeName}{"\n"}'
fi
ok=true
[ "$v" = "Pass" ] || { echo "::error::$name: verdict ${v:-none}, expected Pass"; ok=false; }
if [ -n "$helper" ]; then
  [ "$(kubectl -n demo get "$helper" -o jsonpath='{.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution.nodeSelectorTerms[0].matchFields[0].values[0]}')" = "$node" ] || { echo "::error::$name: helper affinity is not on $node"; ok=false; }
  [ "$(kubectl -n demo get "$helper" -o jsonpath='{.spec.nodeName}')" = "$node" ] || { echo "::error::$name: helper not scheduled on $node"; ok=false; }
  kubectl -n demo get "$helper" -o jsonpath='{range .spec.tolerations[*]}{.operator}/{.effect}/{.key}{"\n"}{end}' | grep -qx 'Exists/NoSchedule/' || { echo "::error::$name: no NoSchedule toleration"; ok=false; }
else
  echo "::error::$name: no helper pod found"; ok=false
fi
$ok

#!/usr/bin/env bash
# Usage: run-case.sh <case> <app> <FILL_PERCENTAGE> <EPHEMERAL_STORAGE_MEBIBYTES>
# Runs disk-fill against the app in demo with the branch's image, waits for
# the verdict and writes it, the chaosresult and the helper's log to
# out/<case>.{verdict,result,helper}. The workflow's steps check them.
set -euo pipefail
name=$1 app=$2 pct=$3 mib=$4
mkdir -p out
before=$(kubectl -n demo get pods -o name | grep -- "-helper-" || true)
kubectl apply -f - <<YAML
apiVersion: litmuschaos.io/v1alpha1
kind: ChaosEngine
metadata:
  name: $name
  namespace: demo
spec:
  engineState: active
  annotationCheck: "false"
  appinfo: {appns: demo, applabel: app=$app, appkind: deployment}
  chaosServiceAccount: disk-fill-sa
  jobCleanUpPolicy: retain
  experiments:
    - name: disk-fill
      spec:
        components:
          env:
            - {name: TOTAL_CHAOS_DURATION, value: "20"}
            - {name: TARGET_CONTAINER, value: main}
            - {name: FILL_PERCENTAGE, value: "$pct"}
            - {name: EPHEMERAL_STORAGE_MEBIBYTES, value: "$mib"}
            - {name: CONTAINER_RUNTIME, value: containerd}
            - {name: SOCKET_PATH, value: /run/containerd/containerd.sock}
            - {name: LIB_IMAGE, value: "$IMAGE"}
            - {name: LIB_IMAGE_PULL_POLICY, value: IfNotPresent}
YAML
v=""
for i in $(seq 1 60); do
  v=$(kubectl -n demo get chaosresult "$name-disk-fill" -o jsonpath='{.status.experimentStatus.verdict}' 2>/dev/null || true)
  [ -n "$v" ] && [ "$v" != "Awaited" ] && break
  sleep 10
done
echo "${v:-none}" > "out/$name.verdict"
kubectl -n demo get chaosresult "$name-disk-fill" -o jsonpath='{.status.experimentStatus}' > "out/$name.result" 2>/dev/null || true
helper=$(comm -13 <(echo "$before" | sort) <(kubectl -n demo get pods -o name | grep -- "-helper-" | sort) | head -1)
if [ -n "$helper" ]; then kubectl -n demo logs "$helper" > "out/$name.helper" 2>&1 || true; else : > "out/$name.helper"; fi
echo "== $name ($app): verdict ${v:-none}, helper ${helper:-none}"
cat "out/$name.result"; echo
cat "out/$name.helper"

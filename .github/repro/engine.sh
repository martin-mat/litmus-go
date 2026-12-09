#!/usr/bin/env bash
# Usage: engine.sh <engine-name>: a pod-network-latency ChaosEngine against
# the nginx Deployment in demo.
cat <<YAML
apiVersion: litmuschaos.io/v1alpha1
kind: ChaosEngine
metadata:
  name: $1
  namespace: demo
spec:
  engineState: active
  annotationCheck: "false"
  appinfo:
    appns: demo
    applabel: app=nginx
    appkind: deployment
  chaosServiceAccount: pod-network-latency-sa
  jobCleanUpPolicy: retain
  experiments:
    - name: pod-network-latency
      spec:
        components:
          env:
            - name: TOTAL_CHAOS_DURATION
              value: "30"
            - name: NETWORK_LATENCY
              value: "2000"
            - name: NETWORK_INTERFACE
              value: eth0
            - name: CONTAINER_RUNTIME
              value: containerd
            - name: SOCKET_PATH
              value: /run/containerd/containerd.sock
YAML

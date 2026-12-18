#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout first, then removes the binding and the ServiceAccount.
set -eu

# Cluster trust and the broker's own credential.
#   KUBE_CA_B64         the cluster CA, base64 PEM (a public value; resource attribute)
#   BSH_KUBE_API_SERVER the API server URL (resource attribute)
#   BSH_KUBE_TOKEN      the broker's token or a secret reference (preferred); or set
#                       EKS_CLUSTER and the script uses a short-lived `aws eks get-token`
: "${KUBE_CA_B64:?KUBE_CA_B64 is not set (resource attribute: cluster CA, base64)}"
ca="${TMPDIR:-/tmp}/bsh-kube-ca-$$.pem"
trap 'rm -f "$ca"' EXIT
printf '%s' "$KUBE_CA_B64" | base64 -d > "$ca"
BSH_KUBE_CA_CERT="$(cat "$ca")"
export BSH_TRANSPORT=kubernetes BSH_KUBE_CA_CERT
if [ -z "${BSH_KUBE_TOKEN:-}${BSH_KUBE_TOKEN_FILE:-}" ]; then
  : "${EKS_CLUSTER:?set BSH_KUBE_TOKEN (or BSH_KUBE_TOKEN_FILE), or EKS_CLUSTER for aws eks get-token}"
  BSH_KUBE_TOKEN="$(aws eks get-token --cluster-name "$EKS_CLUSTER" --region "${AWS_REGION:-us-east-1}" --output json | jq -r .status.token)"
  export BSH_KUBE_TOKEN
fi

bsh checkin k8s --method serviceaccount-token --mode bridge

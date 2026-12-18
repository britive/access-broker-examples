#!/bin/sh
# Britive permission: checkout
# Recorded in-browser shell into a Kubernetes pod through Bridge. See README.md.
#
# Creates the ServiceAccount, binding and token like bsh-k8s-serviceaccount-token, then registers a
# Bridge Kubernetes exec checkout for the pod. Browser only; the user never holds a cluster
# credential.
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

# Exec target: BSH_KUBE_POD, or the first Running pod that matches KUBE_POD_SELECTOR in the
# namespace. The lookup needs a literal token in this process, so with a secret reference in
# BSH_KUBE_TOKEN set BSH_KUBE_POD explicitly.
if [ -z "${BSH_KUBE_POD:-}" ]; then
  case "${BSH_KUBE_TOKEN:-}" in
    ""|*://*) echo "ERROR: set BSH_KUBE_POD: the pod lookup needs a literal broker token" >&2; exit 3 ;;
  esac
  BSH_KUBE_POD="$(curl -sf --cacert "$ca" -H "Authorization: Bearer $BSH_KUBE_TOKEN" \
    "${BSH_KUBE_API_SERVER%/}/api/v1/namespaces/${BSH_KUBE_NAMESPACE}/pods?labelSelector=${KUBE_POD_SELECTOR:-}" \
    | jq -r '[.items[] | select(.status.phase=="Running")][0].metadata.name // empty')"
  [ -n "$BSH_KUBE_POD" ] || { echo "ERROR: no Running pod for '${KUBE_POD_SELECTOR:-}' in ${BSH_KUBE_NAMESPACE}" >&2; exit 5; }
  export BSH_KUBE_POD
fi
bsh checkout k8s --method serviceaccount-token --mode bridge

#!/bin/sh
# Britive permission: checkout
# Namespace-scoped Kubernetes ServiceAccount token for kubectl. See README.md.
#
# bsh creates a ServiceAccount, binds BSH_KUBE_ROLE (or BSH_KUBE_CLUSTER_ROLE) in
# BSH_KUBE_NAMESPACE and mints a token that expires with the checkout. bsh returns the API
# server, namespace and token but no kubeconfig, so this script builds one and drops the bare
# token from the output: Britive silently drops a checkout whose script output is several
# kilobytes (about 8 KB failed, about 4 KB worked).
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

out="$(bsh checkout k8s --method serviceaccount-token)" || exit $?
cluster="${KUBE_CLUSTER_NAME:-${EKS_CLUSTER:-cluster}}"
printf '%s' "$out" | jq -c --arg ca "$(printf '%s' "$KUBE_CA_B64" | tr -d ' \r\n')" --arg cluster "$cluster" '
  . as $o
  | ("britive-" + $cluster) as $ctx
  | del(.bearer_token)
  | . + {context: $ctx,
         kubeconfig: ("apiVersion: v1\nkind: Config\nclusters:\n- name: \($cluster)\n  cluster:\n    server: \($o.api_server)\n    certificate-authority-data: \($ca)\nusers:\n- name: \($o.username)\n  user:\n    token: \($o.bearer_token)\ncontexts:\n- name: \($ctx)\n  context:\n    cluster: \($cluster)\n    user: \($o.username)\n    namespace: \($o.namespace)\ncurrent-context: \($ctx)")}'

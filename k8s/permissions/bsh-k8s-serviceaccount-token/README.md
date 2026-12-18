# bsh-k8s-serviceaccount-token

A namespace-scoped Kubernetes token for `kubectl` that expires with the checkout.

On checkout, `bsh` creates a ServiceAccount, binds an existing Role (or ClusterRole) to it in one
namespace and requests a token for `BSH_SESSION_DURATION` (10 minutes to 24 hours; the API server
can shorten it). `bsh` returns the API server, namespace and token but no kubeconfig, so
`checkout.sh` builds one and removes the bare token from the output. Britive silently drops a
checkout whose script output is several kilobytes, so the token appears only inside the
kubeconfig. On check-in, `bsh` removes the binding and the ServiceAccount, which revokes the token.

Journey: <https://learn.britive.com/integrations/infrastructure/kubernetes/namespace-token-with-bsh/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | |
| `BSH_SESSION_DURATION` | `profile.timeout` | Token lifetime. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output. |
| `BSH_KUBE_API_SERVER` | `resource.<api server attribute>` | |
| `KUBE_CA_B64` | `resource.<CA attribute>` | The cluster CA, base64 PEM (a public value). |
| `BSH_KUBE_NAMESPACE` | `resource.<namespace attribute>` | |
| `BSH_KUBE_ROLE` | a Role name | **Or** `BSH_KUBE_CLUSTER_ROLE` for a ClusterRole such as `edit`. Exactly one. |
| `BSH_KUBE_CLUSTER_ROLE_SCOPE` | `namespace` | With `BSH_KUBE_CLUSTER_ROLE`: bind it only in the namespace. Default `cluster`. |
| `BSH_KUBE_TOKEN` | a secret reference | The broker's own token. Or set `EKS_CLUSTER` and the script uses `aws eks get-token`. |
| `KUBE_CLUSTER_NAME` | optional | Name used in the kubeconfig. Default: `EKS_CLUSTER` or `cluster`. |

The broker's identity needs `create`, `get` and `delete` on `serviceaccounts` and `rolebindings`,
`create` on `serviceaccounts/token`, and **`bind` on the Role it grants**.

## Response templates

Use raw-text templates written as YAML or shell. `pybritive` prints only the keys of a result that
parses as JSON. A `Kubectl-Setup` template that writes the kubeconfig to a file and exports
`KUBECONFIG` is used with `eval "$(pybritive checkout "Resources/<resource>/<profile>/Kubectl-Setup")"`;
a pipe to `sh` loses the export in a subshell.

## Tested with

Britive Bridge 3.0.2 (co-located broker) and bsh 0.2.0, in November 2026, against an Amazon EKS cluster: checkout,
`kubectl` with the generated kubeconfig, check-in. EKS specifics: the broker token comes from
`aws eks get-token`, mapped through an access entry to a group with the rights above; the
endpoint and CA come from the resource. The script was also run against stand-ins for `bsh`,
`aws` and `curl` for the kubeconfig output.

**Not re-run on Bridge 4.0.0 or bsh 0.3.1** [VERIFY]: run one checkout and check-in before relying on it.

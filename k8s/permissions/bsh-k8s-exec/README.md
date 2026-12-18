# bsh-k8s-exec

A recorded shell in a Kubernetes pod, in the browser, through Bridge. The user holds no cluster
credential.

On checkout, `bsh` creates a ServiceAccount, binds a Role and mints a token as in
`bsh-k8s-serviceaccount-token`, then registers a Bridge Kubernetes exec checkout for the pod.
`checkout.sh` picks the first Running pod that matches `KUBE_POD_SELECTOR` when `BSH_KUBE_POD` is
not set. On check-in, `bsh` ends the Bridge checkout, then removes the binding and the
ServiceAccount.

Journey: <https://learn.britive.com/integrations/infrastructure/kubernetes/recorded-pod-shell/>

## Permission variables

Everything in `../bsh-k8s-serviceaccount-token/README.md`, plus:

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_BRIDGE_RECORD_SESSION` / `BSH_BROWSER_ENABLED` | `true` | |
| `BSH_NATIVE_ENABLED` | `false` | Kubernetes exec is browser only. |
| `BSH_KUBE_POD` | pod name | Or leave empty and set `KUBE_POD_SELECTOR`. With a secret reference in `BSH_KUBE_TOKEN` you must set the pod. |
| `KUBE_POD_SELECTOR` | e.g. `app=web` | Label selector for the pod lookup. |
| `BSH_KUBE_CONTAINER` | optional | Container, when the pod has several. |
| `BSH_KUBE_COMMAND` | `/bin/sh` | A plain string. A JSON list becomes one argument and the exec exits in under a second. |
| `BSH_KUBE_TTY` | `true` | Without it Bridge attaches without a terminal and disconnects. |

The Role must grant `get` on `pods` and `create` on `pods/exec`.

## Trust

Two connections need the cluster CA. `bsh` verifies the API server with `BSH_KUBE_CA_CERT`
(set by the script from `KUBE_CA_B64`). Bridge verifies the cluster for the exec WebSocket with its
own trust store: Bridge 3.0.2 has no per-checkout cluster CA, so add the cluster CA to
`BRIDGE_EXTRA_CA_CERTS` (the `ExtraCaCertsPem` parameter on AWS), appended to any CAs already
there, or sessions fail with `x509: certificate signed by unknown authority` [VERIFY on newer
releases]. The cluster's firewall must admit Bridge, not only the broker, on the API server port.

## Tested with

Britive Bridge 3.0.2 (co-located broker) and bsh 0.2.0, in November 2026, against an Amazon EKS cluster: browser
shell opened in a pod, session recorded, check-in removed the ServiceAccount. The script was also
run against stand-ins for `bsh`, `aws` and `curl` for the pod lookup.

**Not re-run on Bridge 4.0.0 or bsh 0.3.1** [VERIFY]: run one checkout and check-in before relying on it.

# Review instructions

The only file with review rules, read by Claude Code Review and by CodeRabbit (as a code guideline). `.coderabbit.yaml` sets only CodeRabbit's behaviour.

Be concise and direct. No pleasantries, only concrete, actionable comments.

## What Important means here

Anything that breaks a Security rule below is Important.

## Cap the nits

Report at most five Nits per review.

## Do not report

- `sealed-secret.yaml` and `*-sealed-secret.yaml`: SealedSecret ciphertext
- `*.pem` files
- `.docs/images/`: diagrams that can't be edited in a PR

## Always check

### `tools/`, `infra/`, `apps/`, `charts/`

Security: flag anything that grows the attack surface or blast radius.

- Ingress names its entrypoint. HTTP VPN-only: entrypoint `websecure`, middleware `default-http-vpn-only@kubernetescrd`. TCP: the entrypoint configured in `infra/traefik/values.yaml`, middleware `tcp-vpn-only` from `default`. `public` only for public apps and the paths a tool must serve to the internet (share links, a tracker), with a middleware on those that accept writes or logins.
- Pods: runAsNonRoot, no privilege escalation, drop ALL, seccomp RuntimeDefault, read-only root fs where possible, no ServiceAccount token unless the pod has its own ServiceAccount. Requests and limits on every component and job of an app in `apps/`, set in `apps/<app>/values.yaml`. None on infra, tools or the database.
- hostNetwork, hostPID, hostIPC, hostPath outside `/home/server/`, hostPort, privileged or extra capabilities need a reason, as a PolicyException in `.github/policies/pod-security.yaml`.
- Tool data: hostPath `type: Directory`, never `DirectoryOrCreate`, so a missing or unmoved directory stops the pod instead of starting it empty.
- Secrets only as SealedSecrets, never in values.yaml, env or plain Secrets.
- Images and charts pinned, never `latest`.
- NetworkPolicies no wider (sources, destinations, ports) than needed.

Consistency: same kind of component, same shape.

- Every namespace: default-deny NetworkPolicies plus explicit allows, named `<source>-to-<target>` (a namespace, `nobody`, `vpn` or `apiserver`, e.g. `traefik-to-gatus`, `atlas-to-dns`, `apiserver-to-cnpg`). Ingress in the target's namespace, egress in the source's.
- Pod Security labels via managedNamespaceMetadata: apps `enforce: restricted`, tools `warn`/`audit: restricted`, infra `warn`/`audit: baseline`.
- Every Application has its own `destination.namespace` with `CreateNamespace=true`.
- New tool, like its peers: `networkpolicy.yaml` with `traefik-to-<tool>` and `gatus-to-<tool>`, a check in `tools/gatus/values.yaml`, an Application in `infra/argocd/applications/` with the resources finalizer, prune, selfHeal and `CreateNamespace=true`.
- Own apps via `charts/app` (`apps/<app>/values.yaml`), the Application pins a published chart version, the same one in every app's Application.
- Upstream charts over hand-written manifests where possible, values in this repo (`$values`).
- Names: namespace, directory, Application, Service and VPN host are the tool's name, with dashes. Public paths of a tool get their own proxied host named by function (`share.`, `stats.`), never the VPN host.
- HTTP Services listen on port `80` named `http`; TCP Services keep their protocol port.
- Reuse existing patterns instead of adding new ones.

### `charts/app/`

Every change bumps the version in `Chart.yaml` and must work with the values of every app in `apps/`. A new chart version goes into every app's Application in the same PR, not into one app.

### `.docs/`

README, `.docs` and TODO must match the code changes in the PR.

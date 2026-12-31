# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

GitOps repo for a single-node k0s cluster on a Mac Mini (node `myserver.home`, LAN IP `192.168.1.100`, VPN IP `192.168.0.1`, API VIP `192.168.1.101` as `k0s.czubinski.dev`). Argo CD applies everything in `infra/`, `apps/` and `tools/` from `main`. Nothing gets `kubectl apply`'d by hand, and `selfHeal` reverts manual changes. The README and `.docs/` explain the design. Read the relevant doc before you change a subsystem.

## Commands

No build. CI (`.github/workflows/check.yaml`) renders every Helm-based Application and validates the output with kubeconform. It fails if `charts/app` differs from the chart published on GHCR under the same version. It also checks every workload (rendered and plain) against the Pod rules under [Security](#security) with the Kyverno CLI: policies and their exceptions in `.github/policies/pod-security.yaml`, requests and limits not checked. `.github/workflows/trivy.yaml` scans upstream images daily and lists every CRITICAL CVE that has a fix in one issue, `Vulnerability Dashboard`, closed when the list is empty (`apps/` images are skipped, their tags aren't in git). `.github/workflows/gitleaks.yaml` scans the git history on every push, `.gitleaks.toml` allows SealedSecret ciphertext. `.github/workflows/claude.yaml` answers `@claude` on PRs (Sonnet, may push obvious fixes), `.github/workflows/claude-review.yaml` reviews every push to a non-draft PR against `REVIEW.md` (Sonnet, comments only, skips Renovate and `.md`-only changes). `.github/workflows/claude-renovate.yaml` checks Renovate PRs for breaking changes and fails when one needs an edit or a manual step. To check locally:

```sh
# charts/app with one app's values (repeat for every app in `apps/`)
helm lint charts/app -n atlas -f apps/atlas/values.yaml
helm template atlas charts/app -n atlas -f apps/atlas/values.yaml

# plain manifests (CI takes the Kubernetes version from k0s in cluster/k0sctl.yaml, now 1.36.2)
kubeconform -strict -summary -ignore-missing-schemas -kubernetes-version 1.36.2 -skip SealedSecret \
  -ignore-filename-pattern 'values.yaml' -ignore-filename-pattern 'k0sctl.yaml' tools infra cluster
```

Seal a secret with `scripts/create-secret.sh`, on `PATH` through `flake.nix` (direnv or `nix develop`), together with `kubectl`, `kubeseal`, `helm`, `kubeconform`, `k0sctl` and `openssl`. It creates or updates the namespace's `sealed-secret.yaml`. Leave out `value` for a hidden prompt, so the plaintext stays out of shell history. `ghcr-pull` takes no key or value: the script copies it from a namespace that already has it. A new file deploys only if its Application's `directory.include` lists it.

```sh
create-secret.sh <namespace> <name> [key] [value]
create-secret.sh <namespace> ghcr-pull
```

Read secrets with `scripts/get-secret.sh`: it lists a namespace's secrets, with `name` the secret's keys, with `key` it prints the decrypted value. It reads the server, with `local` as the last argument the repo's `sealed-secret.yaml` (also before it's deployed). Decrypting a `local` value reads the controller's private key from the cluster into memory and never writes it to disk. A value is printed only when run from a terminal (`| wl-copy` works). It's for the user: Claude never runs it with a `key`.

```sh
get-secret.sh <namespace> [name] [key]
get-secret.sh <namespace> [name] [key] local
```

Query an app's Postgres with `scripts/psql.sh`: it runs `psql` as `postgres` in the CNPG primary through `kubectl exec`, on the database `<app>`. No secret is read. Leave out `sql` for an interactive shell, or pipe a file.

```sh
psql.sh <app> [sql]
psql.sh <app> < query.sql
```

Query an app's DuckLake with `scripts/lake.sh`. It runs the image's `duckdb` CLI through `kubectl exec` in the running pod that mounts `<app>-lake` and reads the image's `/app/lake.sql`, which attaches the lake `READ_ONLY` through the libpq variables `PG*`, which `lake: true` sets from `<app>-pg-app`. The credentials stay in the pod. Leave out `sql` for an interactive shell, or pipe a file.

```sh
lake.sh <app> [sql]
lake.sh <app> < query.sql
```

Back up an app to a local directory (it must exist, outside the repo) with `scripts/backup-psql.sh` (`pg_dump` custom format, restored with `pg_restore`) and `scripts/backup-lake.sh` (tar of `/lake`). An app with a lake needs both, Postgres first: it holds the catalog, which must not list files newer than the tar. Don't run DuckLake cleanup or compaction in between. A leftover `.part` file is a failed backup.

```sh
backup-psql.sh <app> <directory>
backup-lake.sh <app> <directory>
```

## Architecture

**App of apps.** The `argocd` Application (`infra/argocd/applications/argocd.yaml`) deploys Argo CD itself, the files in `infra/argocd/` and one child Application per file in `infra/argocd/applications/`. A Helm-based Application has up to three sources: the chart (upstream, or `charts/app` from GHCR) with `valueFiles: $values/...`, this repo as `ref: values`, and this repo again with `path` + `directory.include` for extra manifests (sealed secrets, NetworkPolicies, ingresses). A plain-manifest Application has a single `source.path`.

**Three tiers, each with its own shape:**

| tier     | how it's deployed                                                                 | access                                                      | Pod Security labels                  |
| -------- | --------------------------------------------------------------------------------- | ----------------------------------------------------------- | ------------------------------------ |
| `apps/`  | `values.yaml` for the shared `charts/app` chart, Application pins a chart version | `public` via Cloudflare tunnel, `vpn`, or none (no Ingress) | `enforce`/`warn`/`audit: restricted` |
| `tools/` | upstream chart + `values.yaml` where one exists, else plain manifests             | VPN only, except paths that must be public                  | `warn`/`audit: restricted`           |
| `infra/` | upstream chart or plain manifests                                                 | n/a                                                         | `warn`/`audit: baseline`             |

The labels are set through the Application's `managedNamespaceMetadata`. Tools keep data in `hostPath` under `/home/server/<tool>/` with `type: Directory`, created by hand and owned by the pod's uid (kubelet would create a missing one as root, which a non-root pod can't write, and an empty one hides lost data), use `strategy: Recreate` and `revisionHistoryLimit: 3`.

**`charts/app`.** A list of `components`, each rendered as a Deployment, plus a Service when it has a `port`. A top-level `image` is the default for every component and job, `command` overrides the image's entrypoint. `jobs` render as Argo `Sync` hook Jobs (migrations), wave `1`, and then the Deployments move to wave `2`. The Ingress routes each component's `paths` on `host` (default `<release>.czubinski.dev`). `access` (`public`/`vpn`/`github`) picks the Traefik entrypoint and middleware. `values.schema.json` has `additionalProperties: false`, so a new value needs a schema entry. `secretEnv` maps `ENV: secret` or `ENV: secret/key`. The root fs is read-only: `/tmp` is an `emptyDir`, and `writablePaths` adds one `emptyDir` per path. The chart also ships the app's NetworkPolicies (`nobody-to-<app>` instead of `traefik-to-<app>` when no component has a `port`), so app policies are changed here, not in `apps/`.

**Traffic.** Public: Cloudflare → `cloudflared` → Traefik entrypoint `public`. Private: WireGuard → Traefik `websecure` (HTTP, middleware `default-http-vpn-only@kubernetescrd`) or a TCP entrypoint from `infra/traefik/values.yaml` (`IngressRouteTCP` with middleware `tcp-vpn-only` from namespace `default`). A `public` route that accepts writes or logins gets a middleware: `http-gh-only` (GitHub IP ranges only) or `http-ratelimit` (per `CF-Connecting-IP`). Details: `.docs/network.md`.

**NetworkPolicies.** Every namespace is default-deny, plus one policy per allowed path, named `<source>-to-<target>` (`traefik-to-gatus`, `atlas-to-dns`, `nobody-to-<ns>` is the deny). Ingress policies live in the target's namespace, egress policies in the source's. Apps also get egress limits: DNS, their own pods, their Postgres on 5432 and the internet, but not RFC1918 ranges. Tools get them when they're public, fetch what they're told, or need no network (`<tool>-to-nobody`, no egress at all).

**Updates.** Two separate paths, which must not overlap:

- `apps/`: Argo CD Image Updater moves image tags to the newest `vX.Y.Z` on GHCR and writes them to the Application as `helm.parameters`, not to git. `tag: v0.0.1` in `values.yaml` is only a baseline, and Renovate is disabled for `apps/**`.
- Everything else: Renovate PRs, opened any time, 3-day minimum release age. Patches, minors and every CI bump (actions, and CLI tools in a workflow's `env` under `# renovate: depName=<owner>/<repo>`) are automerged by rebase between 1:00 and 5:59 once checks pass. Majors, 0.x minors and every k0s bump (`cluster/k0sctl.yaml`, then `k0sctl apply`) are merged by hand. `renovate.json` rewrites commit messages to follow the commit conventions below. If a new package's name doesn't match its directory/Application name, add a `commitMessageTopic` packageRule.

**Postgres.** `postgres: true` at the top of an app's values creates a CNPG `Cluster` `<app>-pg` (credentials in the generated `<app>-pg-app` secret) and its NetworkPolicies. It also needs a static PV in `infra/cnpg/persistentvolumes.yaml` (`claimRef` `<app>/<app>-pg-1`, path `/home/server/postgres/<app>` created by hand on the host) and `sync-wave: "1"` on the Application. `postgres: true` on a component or job connects it: the chart sets `DATABASE_URL` and `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` from `<app>-pg-app`, and fails if `secretEnv` sets one of them too. `lake: true` on a component or job does the same and mounts the PVC `<app>-lake` at `/lake` for a DuckLake warehouse (catalog in the app's Postgres, no server; the image must ship the `ducklake` and `postgres` extensions, plus the `duckdb` CLI and `/app/lake.sql` for `lake.sh`). It needs a static PV in `infra/lake/persistentvolumes.yaml` (`claimRef` `<app>/<app>-lake`, path `/home/server/lake/<app>` owned by uid `1000`). Details: `.docs/database.md`.

**Sync waves.** SealedSecrets `-1`, default `0` (operators such as `cnpg`), Applications with `postgres: true` `1`.

## Rules

### Consistency

Components of the same kind have the same shape. Before you add or change something, look at its peers (the other tools, the other Applications, the other NetworkPolicies) and copy their structure, field order and naming. Add a new pattern only when no existing one fits.

When you change something in one file and the same improvement applies to its peers, apply it to all of them in the same change. The commit history does this too: `tools: recreate strategy`, `tools: non-root, read-only fs, drop ALL`. If you skip a peer on purpose, say why.

A new tool comes with all of these:

- an Application in `infra/argocd/applications/` with `resources-finalizer.argocd.argoproj.io`, `prune`, `selfHeal`, `CreateNamespace=true` and the tool-tier PSA labels
- `networkpolicy.yaml` with `traefik-to-<tool>` and `gatus-to-<tool>`
- a check in `tools/gatus/values.yaml`
- Renovate coverage (an image under `tools/` is picked up automatically, a chart in its Application too)
- the docs listed under [Docs](#docs)

Names: a tool's namespace, directory, Application, Service and VPN host are its name, with dashes (`change-detection`, `basic-memory.czubinski.dev`). One DNS name can't be both public and VPN (VPN hosts are DNS-only records for `192.168.0.1`), so a tool's public paths get their own proxied host, named by function (`share.czubinski.dev` for Zipline, `stats.czubinski.dev` for the Umami tracker, `argo.czubinski.dev` for the Argo CD webhook).

Ports: every HTTP Service listens on `80` (port name `http`) and targets the image's port, so Ingresses and Gatus checks never name a port. TCP Services keep their protocol port (`445`, `22000`). `charts/app` does the same for app components.

Ingress files are named by protocol: `ingress.yaml` holds every HTTP `Ingress` of a component, whatever the entrypoint (an `IngressRoute` only where an `Ingress` can't express the rule, such as Zipline's anchored `PathRegexp`), `ingress-tcp.yaml` every `IngressRouteTCP`.

A `charts/app` change bumps `Chart.yaml` `version` and must render with the values of every app in `apps/`. Every app's Application pins the same `charts/app` version, so a new version goes into all of them in the same change, not into one app.

Review rules live only in `REVIEW.md`. Claude Code Review and CodeRabbit (code guidelines, read by default) both read it, `.coderabbit.yaml` sets only CodeRabbit's behaviour.

### Security

Make every change as secure as the component allows, especially in `tools/`. Flag anything that grows the attack surface or blast radius:

- Ingress always names its entrypoint. `public` only for public apps and the paths a tool must serve to the internet (share links, a tracker), everything else VPN-only through the middlewares above.
- Pods: `runAsNonRoot`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`, `readOnlyRootFilesystem: true` with `emptyDir` for writable paths where the image allows it, `automountServiceAccountToken: false` unless the pod has its own ServiceAccount. Requests and limits on every component and job of an app in `apps/`, set in its `values.yaml`, never hardcoded in `charts/app`. Infra, tools and the database server (Postgres) have none.
- `hostNetwork`, `hostPID`, `hostIPC`, `hostPath` outside `/home/server/`, `hostPort`, `privileged` or added capabilities need a stated reason, as a `PolicyException` in `.github/policies/pod-security.yaml`, which lists the current ones with their reasons.
- Secrets only as SealedSecrets, never in `values.yaml`, `env` or plain Secrets.
- Images and charts pinned to a version, never `latest`.
- NetworkPolicies no wider (sources, destinations, ports) than needed.
- Never decode or print secret values from the cluster, not even partially. Debug with metadata, SealedSecret status/events and logs, and ask the user to check a value themselves.

### Docs

After any change, check whether `README.md`, `.docs/*.md` or `.docs/TODO.md` describe what you changed, and update them in the same change. Keep their terse style.

- README body links only to `.docs/` documents. Repo paths go in backticks, no external links. The Services section is the exception: public apps link to their live URL, tools to their project page, own apps without a public URL have no link.
- `.docs/images/*.png` are diagrams that can't be edited here. If a change makes one outdated, tell the user.

### Commits

Messages are lowercase, with no trailing period. `{name}` is the app or directory (`traefik`, `gatus`).

- **Bump** (Renovate or by hand): `{name} v{version}`, e.g. `traefik v42.0.0`
- **Update, no bump:** `{name}: {changes}`, e.g. `gatus: networkpolicies`. No `v{version}`, because the commit changes no version. Also used for things without a version, e.g. `kubelet: worker profile`
- **Update and bump:** `{name} v{version}: {changes}`, e.g. `cloudflared v2026.10.3: read-only fs`
- **Init:** `{name} v{version}: init`, e.g. `gatus v1.5.0: init`. `{version}` is the version the app starts with, or the first version tracked in the repo if it started on `latest`
- **Init, own app:** `{name} v0.0.1: init`, e.g. `atlas v0.0.1: init`. Own apps (`apps/`) always start at `v0.0.1`
- **Init, no version:** `{name}: init`, e.g. `namespaces: init`. For plain resources without a version
- **Several tools:** `tools: {changes}`, e.g. `tools: recreate strategy`. For a change to the `tools/` directory as a whole (sometimes cloudflared). A change to one tool uses that tool's name
- **CI, Renovate, CodeRabbit, `REVIEW.md`:** `ci: {changes}`, e.g. `ci: renovate commit format`
- **Docs:** `docs: {changes}`, e.g. `docs: commit conventions`

`charts/app` commits use `helm` as `{name}`, e.g. `helm v0.2.0: postgres per app`.

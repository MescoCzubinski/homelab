# Tools

Self-hosted tools, each synced by its own Argo CD Application, either as plain manifests or an upstream Helm chart. All are VPN-only and reachable only through Traefik, except the share links of [Zipline](#zipline), and their data lives in `hostPath` under `/home/server/`

![Tools](images/tools.png)

Dashed `svc` boxes are config only: Traefik reads pod IPs from them and connects to pods directly.

## Addresses and data

Pods run non-root, and each data directory must be owned by the pod's uid on the host: `1000:1000`, Gatus `65534:65534`.

- **Basic Memory:** MCP server at `memory.czubinski.dev/mcp`, notes in `/home/server/basic-memory/data`, SQLite index and embedding model in `/home/server/basic-memory/config`
- **Beszel:** server monitoring at `beszel.czubinski.dev`, data in `/home/server/beszel/hub-data`
- **ConvertX:** file conversion at `convert.czubinski.dev`, data in `/home/server/convertx/data`
- **Gatus:** uptime checks and status page at `gatus.czubinski.dev`, data in `/home/server/gatus/data` (SQLite)
- **Stirling PDF:** PDF tools at `stirling.czubinski.dev`, data in `/home/server/stirling/config`
- **Syncthing:** file sync at `syncthing.czubinski.dev` and `:22000`, data in `/home/server/syncthing/{config,data}`
- **Samba:** network share `Shared` at `\\192.168.0.1\Shared` (`:445`), data in `/home/server/samba/Shared`
- **Zipline:** file sharing and short links at `zipline.czubinski.dev`, share links at `share.czubinski.dev`, uploads in `/home/server/zipline/uploads`, metadata in its own Postgres `zipline-pg` ([database.md](database.md#postgres))

## Images

Docker Hub wherever the project publishes there. Renovate reads release dates only from Docker Hub, so an update from any other registry never passes `minimumReleaseAge` and stays pending in the Dependency Dashboard.

- **Basic Memory:** `ghcr.io/basicmachines-co/basic-memory`
- **Beszel:** `henrygd/beszel`, agent `henrygd/beszel-agent`
- **ConvertX:** `c4illin/convertx`
- **Gatus:** `twinproduction/gatus`
- **Samba:** `ghcr.io/servercontainers/samba`
- **Stirling PDF:** `stirlingtools/stirling-pdf`
- **Syncthing:** `syncthing/syncthing`
- **Zipline:** `diced/zipline`

## Zipline

The one tool with a public route, so share links open for anyone. One host per entrypoint, and `CORE_DEFAULT_DOMAIN` makes Zipline hand out public links:

- **VPN (`websecure`, `zipline.czubinski.dev`):** everything, dashboard, login and upload API included
- **Public (`public`, `share.czubinski.dev`):** only what a link needs: files `/u/`, `/r/`, `/raw/`, short links `/go/`, view pages `/view/` with `/assets/`, `/api/server/public` and `/api/server/themes`, and the password check `/api/user/{files,urls}/<id>/password` (an `IngressRoute`, because an `Ingress` path can't start with the `^` of an anchored `PathRegexp`, middleware `http-ratelimit`: 5 tries a minute per `CF-Connecting-IP`)
- **Not public:** File Requests (`/request/`), so nobody without the VPN uploads anything
- **Egress:** only DNS and its Postgres on `5432` (`zipline-to-postgres`), no internet, so a compromised pod can't fetch tools or send data out. `FEATURES_VERSION_CHECKING=false`, because the version check calls `api.github.com`
- **Client IPs:** `CORE_TRUSTED_PROXIES=10.244.0.0/16`, so Zipline reads `X-Forwarded-For` from Traefik

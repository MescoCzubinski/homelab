# Tools

Self-hosted tools, each synced by its own Argo CD Application, either as plain manifests or an upstream Helm chart. All are VPN-only and reachable only through Traefik, except the paths a tool must serve to the internet, and their data lives in `hostPath` under `/home/server/`

![Tools](images/tools.png)

Dashed `svc` boxes are config only: Traefik reads pod IPs from them and connects to pods directly.

## Addresses and data

Pods run non-root, and each data directory must be owned by the pod's uid on the host: `1000:1000`, Gatus `65534:65534`.

- **Basic Memory:** MCP server at `memory.czubinski.dev/mcp`, notes in `/home/server/basic-memory/data`, SQLite index and embedding model in `/home/server/basic-memory/config`
- **Beszel:** server monitoring at `beszel.czubinski.dev`, data in `/home/server/beszel/hub-data`
- **changedetection.io:** page change alerts at `changedetection.czubinski.dev`, watches and notification URLs (Discord) set in its UI, data in `/home/server/changedetection/datastore`
- **ConvertX:** file conversion at `convert.czubinski.dev`, data in `/home/server/convertx/data`
- **Gatus:** uptime checks and status page at `gatus.czubinski.dev`, data in `/home/server/gatus/data` (SQLite)
- **Stirling PDF:** PDF tools at `stirling.czubinski.dev`, data in `/home/server/stirling/config`
- **Syncthing:** file sync at `syncthing.czubinski.dev` and `:22000`, data in `/home/server/syncthing/{config,data}`
- **Samba:** network share `Shared` at `\\192.168.0.1\Shared` (`:445`), data in `/home/server/samba/Shared`
- **Umami:** web analytics at `umami.czubinski.dev`, tracker `/app.js` and `/api/send` public, data in its own Postgres `umami-pg` ([database.md](database.md#postgres))
- **Zipline:** file sharing and short links at `zipline.czubinski.dev`, share links at `share.czubinski.dev`, uploads in `/home/server/zipline/uploads`, metadata in its own Postgres `zipline-pg` ([database.md](database.md#postgres))

## Images

Docker Hub wherever the project publishes there. Renovate reads release dates only from Docker Hub, so an update from any other registry never passes `minimumReleaseAge` and stays pending in the Dependency Dashboard.

- **Basic Memory:** `ghcr.io/basicmachines-co/basic-memory`
- **Beszel:** `henrygd/beszel`, agent `henrygd/beszel-agent`
- **changedetection.io:** `dgtlmoon/changedetection.io`
- **ConvertX:** `c4illin/convertx`
- **Gatus:** `twinproduction/gatus`
- **Samba:** `ghcr.io/servercontainers/samba`
- **Stirling PDF:** `stirlingtools/stirling-pdf`
- **Syncthing:** `syncthing/syncthing`
- **Umami:** `umamisoftware/umami`
- **Zipline:** `diced/zipline`

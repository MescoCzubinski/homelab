# Tools

Self-hosted tools, each synced by its own Argo CD Application, as plain manifests or an upstream Helm chart where one exists. They're VPN-only behind Traefik on `<tool>.czubinski.dev`. Paths a tool must serve to the internet get their own public host, because a VPN host resolves to `192.168.0.1` for everyone. Data lives in `hostPath` under `/home/server/<tool>/`, and each directory must exist before the first sync, owned on the host by the uid the pod runs as (`type: Directory`, so a missing one stops the pod). A tool that needs a database gets its own Postgres `<tool>-pg` ([database.md](database.md#postgres)).

![Tools](images/tools.png)

Dashed `svc` boxes are config only: Traefik reads pod IPs from them and connects to pods directly.

| tool               | address                             | public paths                       | data in `/home/server/<tool>/`            |
| ------------------ | ----------------------------------- | ---------------------------------- | ----------------------------------------- |
| Basic Memory       | `basic-memory.czubinski.dev/mcp`    |                                    | `data` (notes), `config` (index, model)   |
| Beszel             | `beszel.czubinski.dev`              |                                    | `hub-data`                                |
| changedetection.io | `change-detection.czubinski.dev`    |                                    | `datastore`, watches and alerts in its UI |
| ConvertX           | `convertx.czubinski.dev`            |                                    | `data`                                    |
| Gatus              | `gatus.czubinski.dev`               |                                    | `data` (SQLite)                           |
| Jellyfin           | `jellyfin.czubinski.dev`            |                                    | `config`, `cache`, shared media           |
| Lidarr             | `lidarr.czubinski.dev`              |                                    | `config`, shared media                    |
| Prowlarr           | `prowlarr.czubinski.dev`            |                                    | `config`                                  |
| qBittorrent        | `qbittorrent.czubinski.dev`         |                                    | `config`, shared media                    |
| Radarr             | `radarr.czubinski.dev`              |                                    | `config`, shared media                    |
| Samba              | `\\192.168.0.1\Shared` (`:445`)     |                                    | `Shared`                                  |
| Sonarr             | `sonarr.czubinski.dev`              |                                    | `config`, shared media                    |
| Stirling PDF       | `stirling.czubinski.dev`            |                                    | `config`                                  |
| Syncthing          | `syncthing.czubinski.dev`, `:22000` |                                    | `config`, `data`                          |
| Umami              | `umami.czubinski.dev`               | `stats.czubinski.dev`: tracker     | Postgres                                  |
| Zipline            | `zipline.czubinski.dev`             | `share.czubinski.dev`: share links | `uploads`, metadata in Postgres           |

Shared media is `/home/server/media`: downloads in `torrents/`, the library in `media/`. Sonarr, Radarr and Lidarr mount all of it, qBittorrent only `torrents/`, Jellyfin only `media/` and read-only.

## Images

Docker Hub wherever the project publishes there. Renovate reads release dates only from Docker Hub, so an update from any other registry never passes `minimumReleaseAge` and stays pending in the Dependency Dashboard.

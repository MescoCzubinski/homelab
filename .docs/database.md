# Database

## Overview

Every app that needs a database gets its own, in its own namespace, switched on in the app's `values.yaml`: PostgreSQL ([Postgres](#postgres)) and a DuckLake warehouse on top of it ([DuckLake](#ducklake)). Nothing is shared between apps.

- **Created by:** `charts/app`, from the app's `values.yaml`
- **Resources:** none on the database pods, and the chart sets no defaults. The app's own components and jobs have theirs in `values.yaml`

## Storage

One static `local` PersistentVolume per app and database on the host, 10 Gi, `Retain`, so the data survives restarts, redeploys and removing the app:

- **Path:** `/home/server/<postgres|lake>/<app>`, created by hand before the first sync
- **Reserved for one app:** `claimRef` names the only claim allowed to use the PV
- **Tied to the node:** the data is a folder on this server's disk, so `nodeAffinity` pins the PV to the node `myserver.home` (`kubernetes.io/hostname`)
- **StorageClass:** `local-postgres` or `local-lake` links the database's PVC to these PVs. They have no provisioner, so Kubernetes never creates volumes itself and only uses the PVs defined by hand

## Access

NetworkPolicies from `charts/app` let in only the app's own pods, on the database's port. The database pods are left out of `traefik-to-<app>` and `<app>-to-internet`, so nothing else reaches them and they reach only DNS (`<app>-to-dns`), plus what each database lists below.

## Postgres

Every app that needs PostgreSQL gets its own PostgreSQL 17 cluster, run by CloudNativePG.

- **Operator:** `cnpg` Application, upstream chart in namespace `cnpg-system`
- **Cluster:** `postgres: true` at the top makes `charts/app` create a `Cluster` `<app>-pg` in the app's namespace, one instance, no replicas
- **Database:** `<app>`, owned by the role `<app>`
- **Superuser:** disabled (`enableSuperuserAccess: false`)
- **Credentials:** CNPG generates the secret `<app>-pg-app` (`username`, `password`, `uri`, ...), so there is no sealed secret for the database. `postgres: true` on a component or job sets `DATABASE_URL` and the libpq variables `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` from it. Only these workloads get them, and the chart fails if `secretEnv` sets one of these names too
- **Sync wave:** an Application with `postgres: true` is at wave `1`, so it syncs after the `cnpg` operator (default wave) and its CRDs
- **Storage:** PVs in [persistentvolumes.yaml](../infra/cnpg/persistentvolumes.yaml), `claimRef` `<app>/<app>-pg-1`, StorageClass `local-postgres`
- **Access:**

| policy               | allows                                                      |
| -------------------- | ----------------------------------------------------------- |
| `cnpg-to-<app>`      | `cnpg-system` to the database on `5432` and `8000` (status) |
| `<app>-to-<app>`     | the app's own pods to the database on `5432`                |
| `<app>-to-apiserver` | the database to the API server (`192.168.1.101:6443`)       |

## DuckLake

An app that needs an analytics warehouse gets a DuckLake, with no server: its catalog is a schema in the app's own Postgres, its data Parquet files on a volume. Each client runs DuckDB in its own process and attaches the lake.

- **Workloads:** `lake: true` on a component or job mounts the PVC `<app>-lake` at `/lake` and sets the same variables as `postgres: true`, for the catalog. Only the workloads that read or write the lake get it
- **Catalog:** a schema in the app's Postgres, so the app needs `postgres: true` at the top
- **Image:** the app's own. It has the `ducklake` and `postgres` extensions installed at build time, because DuckDB would download them into the read-only home directory on the first `ATTACH`. It also ships the `duckdb` CLI and `/app/lake.sql`, which attaches the lake read-only through the `PG*` variables, for `scripts/lake.sh`
- **Storage:** PVs in `infra/lake/` (`lake` Application), `claimRef` `<app>/<app>-lake`, StorageClass `local-lake`, directory owned by uid `1000`, the app's user
- **Access:** no NetworkPolicies of its own. The catalog goes through `<app>-to-<app>` on `5432`, the files are a volume

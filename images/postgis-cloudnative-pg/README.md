# postgis-cloudnative-pg

PostgreSQL with PostGIS for [CloudNativePG](https://cloudnative-pg.io/): Chainguard `postgres-cloudnative-pg` with Chainguard's PostGIS packages added. It replaces `ghcr.io/cloudnative-pg/postgis` (the `system` flavour) as a Cluster's `imageName`.

| | |
|---|---|
| Mirrors | `ghcr.io/cloudnative-pg/postgis:18.6-3.7.0-system-trixie` ([postgis-containers](https://github.com/cloudnative-pg/postgis-containers) at `54d1b962`) |
| Versions | PostgreSQL 18.6, PostGIS 3.7.0, GEOS 3.15.0, PROJ 9.9.0, GDAL 3.13.3 |
| Builder | `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6-dev` |
| Runtime | `cgr.dev/${CG_ORG}/postgres-cloudnative-pg:18.6` |
| User | `26` (same as upstream; CloudNativePG's default `postgresUID`) |
| Extensions | `postgis`, `postgis_raster`, `postgis_topology`, `address_standardizer`, `address_standardizer_data_us` (plus contrib's `fuzzystrmatch`) |
| Platforms | linux/amd64, linux/arm64 |
| Licences | PostgreSQL, GPL-2.0-or-later (PostGIS) |

All pins are in [`versions.env`](versions.env).

## How it's built

1. Copy the runtime image's rootfs into the `-dev` builder.
2. Run `apk add --root` against that copy. The packages come from the builder's configured, entitled APK repository and are pinned to exact versions.
3. Copy only the added packages' files and the updated apk database into the runtime.

This way every added package (gdal, geos, proj and the rest) is recorded in `/usr/lib/apk/db/installed`, so grype and syft see them. The build also checks the extensions' versions and their location under `pg_config --sharedir` and `--pkglibdir`.

## Build and test

```sh
make build IMAGE=postgis-cloudnative-pg CG_ORG=<org>
make test  IMAGE=postgis-cloudnative-pg CG_ORG=<org>
```

`test.sh` runs these stages:
- **Image checks.**
- **Standalone PostgreSQL:** `CREATE EXTENSION` for each extension, `postgis_full_version()` and an `ST_Transform`.
- **Cluster test (OrbStack):** CloudNativePG v1.30.1 from the upstream release manifest (pinned by sha256) with the Chainguard `cloudnative-pg` operator image. It runs a one-instance `Cluster` with `imageName` set to this image, creates `postgis` via `postInitApplicationSQL`, and repeats the SQL checks on the primary.

For the cluster test, the only manifest changes are the operator image and `Always` → `IfNotPresent`, so the node uses images pre-pulled with docker. It takes a `mkdir` lock at `$LOCK_DIR/cnpg` and refuses to run if CloudNativePG is already installed. `KEEP=1` leaves the install in place; `SKIP_CLUSTER=1` skips the cluster step.

## Deviations from upstream

| Area | Upstream | Here | Why |
|---|---|---|---|
| Base | Debian trixie `cloudnative-pg/postgresql` (system) | Chainguard `postgres-cloudnative-pg` | Chainguard base. Barman Cloud is included, as in upstream `system`. |
| Packages | PGDG Debian packages | Chainguard `postgis-18`, `address-standardizer-18` | Chainguard packages only |
| pgRouting | included | **not included** | No pgRouting package in the Chainguard APK repo |
| Tiger geocoder | `postgis_tiger_geocoder` | **not included** | Not packaged by Chainguard |
| GEOS | whatever the PGDG package needs | `geos-3.15` pinned explicitly | `postgis-18` only depends on `so:libgeos_c.so.1`, so apk could pick `geos-3.11`, which lacks `GEOSSplit`. `CREATE EXTENSION postgis` then fails. The build checks for the symbol. |
| Paths | `/usr/lib/postgresql/18/…` | `/usr/lib/postgresql18`, `/usr/share/postgresql18` | Chainguard's PostgreSQL layout. CloudNativePG uses the binaries on `PATH`, so this doesn't matter to it. |
| Default command | `bash` | the base's `docker-entrypoint.sh postgres` | CloudNativePG overrides the command, so either works under the operator |

The runtime has `sh` and `bash`, as the base does (its `docker-entrypoint.sh` needs them), but no `apk`.

## Notes

- **Not byte-for-byte reproducible over time.** `make repro` passes on any given day, but the PostGIS dependencies resolve to whatever the APK repo serves at build time; only the PostGIS, address-standardizer and GEOS packages are pinned.
- **The GEOS dependency is a packaging bug.** `postgis-18` depending on any `libgeos_c.so.1` is worth reporting to Chainguard.
- **Base digests are per org.** Run `make pin CG_ORG=<org>` after changing `CG_ORG`.

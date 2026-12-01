# Summary

Scanned on 2026-11-13 with grype 0.119.0 (DB built 2026-11-12) on linux/arm64. C/H/M/L = Critical/High/Medium/Low. The per-image diffs are in [VULN-COMPARISON.md](VULN-COMPARISON.md).

| # | Image | Version | Status | Bases | Size, ours / upstream (uncompressed) | CVEs ours (C/H/M/L) | CVEs upstream (C/H/M/L) |
|---|---|---|---|---|---|---|---|
| 1 | [ejbca-cert-manager-issuer](../images/ejbca-cert-manager-issuer) | 2.2.2 | Built, tested, reproducible | `go:1.27.3-dev` → `static` | 49.5 MB / 71.5 MB | 1/7/2/0 | 1/7/2/0 |
| 2 | [activemq-artemis-operator](../images/activemq-artemis-operator) | 2.2.2 | Built, tested, reproducible | `go:1.27.3-dev` → `glibc-dynamic` | 54.1 MB / 251.2 MB | 1/11/0/0 | 3/60/161/88 |
| 3 | [activemq-artemis-broker-kubernetes](../images/activemq-artemis-broker-kubernetes) | 3.0.7 (Artemis 2.57.0) | Built, tested, reproducible | `chainguard-base` + Wolfi JRE 21 (runtime shell required) | 375.6 MB / 807.9 MB | 0/14/12/1 | 4/102/489/173 |
| 4 | [activemq-artemis-broker-init](../images/activemq-artemis-broker-init) | 3.0.7 | Built, tested (operator + broker + init on OrbStack), reproducible | `python:3.14.10-dev` → image 3 | 424.3 MB / 999.7 MB | 0/15/14/2 | 4/120/672/184 |
| 5 | [postgis-cloudnative-pg](../images/postgis-cloudnative-pg) | 18.6-3.7.0 | Built, tested (CNPG Cluster), reproducible | `postgres-cloudnative-pg:18.6(-dev)` | 909.0 MB / 1,064.2 MB | 0/8/2/1 | 33/234/221/69 |
| 6 | [ejbca-ce](../images/ejbca-ce) | 9.6.3 | Built from source, tested (H2, Postgres, end-to-end issuance), reproducible | `jdk:openjdk-21.0.13.0.3-dev` → `static` + locked Wolfi rootfs (WildFly 39.0.1) | 704.6 MB / 521.3 MB | 13/78/84/2 | 9/153/366/153 |

Overall: 325 grype findings in ours against 3,692 upstream, 91% fewer.

## Design choices

- **Latest upstream releases**, on the latest Chainguard base tags, pinned by digest. `make pin` re-resolves the digests for your org.
- **No FIPS variants.** Chainguard's FIPS builders are the starting point if you need them.
- **Cluster tests** default to OrbStack (`KUBE_CONTEXT=orbstack`); kind is supported (`KUBE_CONTEXT=kind-<name>`).
- **No catalogue image as a starting point.** `apache-activemq-artemis`, `wildfly` and `postgis` exist in the Chainguard catalogue but aren't available to every org, so none of the builds depends on them:
  - the broker uses the Wolfi JRE plus the verified Apache Artemis release;
  - EJBCA is built from source and deployed on the Wolfi WildFly package;
  - PostGIS adds the Wolfi `postgis-18` package to `postgres-cloudnative-pg`.

## Known issues and options

- **Upstream Go dependency CVEs (images 1 and 2).** All Go findings come from upstream `go.mod` pins (x/net, x/text and, in image 1, cert-manager). Bumping them passes the tests, but isn't applied, to stay faithful to upstream.
- **EJBCA has more Criticals than upstream (13 vs 9).** They come from:
  - Wolfi WildFly 39.0.1 package advisories (fixed in WildFly 40+);
  - Java libraries shared with upstream (bcprov, netty, cxf);
  - WildFly modules that upstream trims out.

  Options: move to WildFly 42 (EJBCA 9.6 support unverified), or trim unused modules (saves about 100 MB).
- **Base digests in images 2 to 6 date from 2026-11-10.** They carry glibc CVE-2026-84243 (fixed in 2.44-r16). `make pin` plus a refresh of `packages.lock` clears it; image 1 has already been re-pinned.
- **PostGIS gaps.** There's no pgRouting or tiger geocoder in the Chainguard repo. `postgis-18` doesn't pin its GEOS version, so the image pins `geos-3.15` explicitly; that's worth reporting as a Chainguard packaging bug.
- **Upstream chart gap.** The ejbca-cert-manager-issuer chart lacks the cert-manager approver ClusterRole for its signer. Deployments need to add it; the test does.
- **Chainguard Libraries.** Not configured for Go, Java or Python. Dependencies come from upstream sources, vendored code or Wolfi packages. `GOPROXY` and `MAVEN_MIRROR` can point at a Libraries-backed mirror; see [NETWORK.md](NETWORK.md).
- **Digests are per Chainguard org.** Orgs can apply their own base overlays (labels, CAs, APK mirrors), so the pinned digests are those of the org the images were developed against. Run `make pin` for yours.
- **Chainguard cloudnative-pg chart.** Not used, so that the test works without it: the test uses the upstream release manifest with the Chainguard operator image.

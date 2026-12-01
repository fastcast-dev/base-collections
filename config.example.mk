# Copy to config.mk (gitignored) and fill in. Every setting can also be given on the make command
# line, which wins. Use `=`, not `?=`, so values here override images/*/versions.env.

# ---- Required -------------------------------------------------------------------------------
# Your Chainguard organization: bases are pulled as $(CG_REGISTRY)/$(CG_ORG)/<image>.
CG_ORG =

# ---- Inside a corporate network (all optional; defaults are the public sources) ---------------
# Registry serving the Chainguard bases. A pull-through remote of https://cgr.dev/, e.g.
#   CG_REGISTRY = registry.example.com/cgr
# CG_REGISTRY = cgr.dev

# Base of the tools image, through your mirror (Wolfi APKs then come from its repositories).
# TOOLS_BASE = registry.example.com/cgr/chainguard/wolfi-base:latest

# Go modules (issuer, operator builders).
# GOPROXY = https://repo.example.com/api/go/go-remote
# GOSUMDB = sum.golang.org

# Maven Central and GitHub release downloads (broker jars, EJBCA JDBC drivers, CNPG manifest).
# MAVEN_MIRROR  = https://repo.example.com/maven-remote
# GITHUB_MIRROR = https://repo.example.com/github-releases

# Apache Artemis release (broker-kubernetes); checksums and GPG keys still apply.
# ARTEMIS_URL      = https://repo.example.com/apache-archive/artemis/artemis/2.57.0/apache-artemis-2.57.0-bin.zip
# ARTEMIS_KEYS_URL = https://repo.example.com/apache-downloads/artemis/KEYS

# Credentials for the mirrors above, as BuildKit secrets (never build args):
# EXTRA_BUILD_FLAGS = --secret id=netrc,src=$(HOME)/.netrc

# Signing identities of your org, so verify-bases doesn't need a chainctl lookup (CI). Get them with
#   chainctl iam account-associations describe <org> -o json
# IMAGE_SYNCER         =
# CUSTOM_IMAGE_BUILDER =

# grype vulnerability DB mirror (a generic remote of https://grype.anchore.io/databases).
# GRYPE_DB_UPDATE_URL = https://repo.example.com/grype/databases

# ---- Tests ----------------------------------------------------------------------------------
# Kube context for cluster tests (contexts containing "prod" are refused).
# KUBE_CONTEXT = orbstack

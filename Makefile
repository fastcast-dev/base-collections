# Rebuilds of open-source images on Chainguard bases. Run `make help`.
#
# Settings come from config.mk (copy config.example.mk), the environment, or the command line;
# the command line wins. Leave IMAGE unset to act on every image, in build order.
#
# The host needs Docker (with buildx) and chainctl. Every other tool runs in the tools image
# (tools/Dockerfile) via scripts/tools.sh; TOOLS_LOCAL=1 uses host tools instead.

SHELL         := bash
.DEFAULT_GOAL := help

-include config.mk

# Build order matters: broker-init builds on broker-kubernetes, and ejbca-ce's test uses the issuer.
IMAGES := ejbca-cert-manager-issuer activemq-artemis-operator postgis-cloudnative-pg \
          activemq-artemis-broker-kubernetes activemq-artemis-broker-init ejbca-ce
PER_IMAGE := pin check-pins check-versions bump verify-bases build multiarch repro test scan sbom all

TOOLS     := scripts/tools.sh
DIST      := dist
BUILDER   ?= rebuild-builder
ARCH      ?= $(shell docker version -f '{{.Server.Arch}}' 2>/dev/null || uname -m)
ARCH      := $(ARCH)
PLATFORMS ?= linux/amd64,linux/arm64
# Registry host (and path) serving the Chainguard bases: cgr.dev, or a pull-through mirror.
CG_REGISTRY ?= cgr.dev

# Passed to scripts and the tools container when set.
CONFIG_VARS := CG_ORG CG_REGISTRY ARCH IMAGE_SYNCER CUSTOM_IMAGE_BUILDER KUBE_CONTEXT SKIP_CLUSTER \
               TOOLS_LOCAL TOOLS_BASE GITHUB_MIRROR GRYPE_DB_UPDATE_URL
$(foreach v,$(CONFIG_VARS),$(if $($(v)),$(eval export $(v))))
# Source mirrors, passed as build args only when set (each Dockerfile defaults to the public source).
MIRROR_VARS := GOPROXY GOSUMDB MAVEN_MIRROR GITHUB_MIRROR

.PHONY: help tools tools-shell report clean require-org builder $(PER_IMAGE)

help:
	@echo 'Usage: make <target> [IMAGE=<name>]     (no IMAGE = every image, in build order)'
	@echo
	@echo '  pin           resolve base image digests for your Chainguard org (once per org)'
	@echo '  bump          after changing UPSTREAM_VERSION: set UPSTREAM_COMMIT and SOURCE_DATE_EPOCH to match'
	@echo '  check-versions  fail if UPSTREAM_COMMIT is not the commit of the UPSTREAM_VERSION tag'
	@echo '  build         verify base signatures, build, load into docker, write dist/<name>.oci.tar'
	@echo '  test          image checks plus a cluster test (SKIP_CLUSTER=1 for image checks only)'
	@echo '  scan          vulnerability counts and sizes, ours vs upstream'
	@echo '  sbom          SPDX SBOM into dist/'
	@echo '  all           build, sbom, scan, test'
	@echo '  multiarch     linux/amd64 + linux/arm64 OCI tar into dist/'
	@echo '  repro         rebuild from scratch and compare digests'
	@echo '  report        scan every image, write docs/VULN-COMPARISON.md'
	@echo '  tools         build the tools image (done automatically on first use)'
	@echo '  tools-shell   shell in the tools image'
	@echo '  clean         remove dist/'
	@echo
	@echo 'Images: $(IMAGES)'
	@echo 'Settings: config.mk (see config.example.mk). CG_ORG=$(or $(CG_ORG),<unset>) CG_REGISTRY=$(CG_REGISTRY)'

tools:
	@$(TOOLS) true && echo "tools image ready"

tools-shell:
	@$(TOOLS) --host-net bash

require-org:
	@[[ -n "$(CG_ORG)" ]] || { echo "CG_ORG is not set: put it in config.mk (see config.example.mk) or pass CG_ORG=<org>"; exit 1; }

# A docker-container builder is needed for attestations and rewrite-timestamp.
builder:
	@docker buildx inspect $(BUILDER) >/dev/null 2>&1 || docker buildx create --name $(BUILDER) --driver docker-container >/dev/null

clean:
	rm -rf $(DIST)

# Repo-wide comparison, ours vs upstream, written to docs/VULN-COMPARISON.md.
report:
	@$(TOOLS) grype db update -q >/dev/null || true
	$(TOOLS) python3 -I scripts/vuln-report.py --arch $(ARCH) --rescan $(if $(CG_ORG),--org $(CG_ORG))

ifeq ($(IMAGE),)

# No IMAGE: run the target for each image in turn.
$(PER_IMAGE):
	@for i in $(IMAGES); do echo "==> make $@ IMAGE=$$i"; $(MAKE) --no-print-directory $@ IMAGE=$$i || exit 1; done

else

DIR := images/$(IMAGE)
ifeq ($(wildcard $(DIR)/versions.env),)
$(error no such image: $(DIR). Images: $(IMAGES))
endif
include $(DIR)/versions.env
# Again, so config.mk can override versions.env values (e.g. a mirrored ARTEMIS_URL).
-include config.mk
# Optional per-image hooks: EXTRA_BUILD_FLAGS (e.g. --build-context), PRE_BUILD (a target to run first).
-include $(DIR)/build.mk

LOCAL_REF      := local/$(IMAGE):$(UPSTREAM_VERSION)
RUNTIME_REPO   := $(firstword $(subst @, ,$(BASE_RUNTIME)))
RUNTIME_DIGEST := $(lastword $(subst @, ,$(BASE_RUNTIME)))

# Every KEY=VALUE in versions.env becomes a build arg (values must not contain spaces).
VERSION_VARS := $(shell sed -nE 's/^([A-Z][A-Z0-9_]*)=.*/\1/p' $(DIR)/versions.env)

BUILD_ARGS = \
	--build-arg CG_ORG=$(CG_ORG) \
	--build-arg CG_REGISTRY=$(CG_REGISTRY) \
	$(foreach v,$(VERSION_VARS),--build-arg $(v)=$($(v))) \
	$(foreach v,$(MIRROR_VARS),$(if $($(v)),--build-arg $(v)=$($(v)))) \
	--build-arg BASE_NAME=$(CG_REGISTRY)/$(CG_ORG)/$(RUNTIME_REPO) \
	--build-arg BASE_DIGEST=$(RUNTIME_DIGEST) \
	$(EXTRA_BUILD_FLAGS)

check-pins:
	@scripts/check-pins.sh $(IMAGE)

# Re-resolve base digests for CG_ORG (digests differ between orgs). Rewrites versions.env and the Dockerfile.
pin: require-org
	@scripts/update-pins.sh $(IMAGE)

# UPSTREAM_COMMIT and SOURCE_DATE_EPOCH must match the git tag for UPSTREAM_VERSION (UPSTREAM_TAG).
check-versions:
	@$(TOOLS) scripts/upstream.sh check $(IMAGE)

bump:
	@$(TOOLS) scripts/upstream.sh bump $(IMAGE)

verify-bases: require-org check-pins
	@scripts/verify-bases.sh $(IMAGE)

build: verify-bases builder $(PRE_BUILD)
	@mkdir -p $(DIST)
	SOURCE_DATE_EPOCH=$(SOURCE_DATE_EPOCH) docker buildx build --builder $(BUILDER) \
		--platform linux/$(ARCH) $(BUILD_ARGS) \
		--provenance=true --sbom=true \
		--output type=oci,dest=$(DIST)/$(IMAGE).oci.tar,name=$(LOCAL_REF),rewrite-timestamp=true \
		$(DIR)
	SOURCE_DATE_EPOCH=$(SOURCE_DATE_EPOCH) docker buildx build --builder $(BUILDER) \
		--platform linux/$(ARCH) $(BUILD_ARGS) \
		--provenance=false --sbom=false \
		--output type=docker,name=$(LOCAL_REF),rewrite-timestamp=true \
		$(DIR)

multiarch: verify-bases builder $(PRE_BUILD)
	@mkdir -p $(DIST)
	SOURCE_DATE_EPOCH=$(SOURCE_DATE_EPOCH) docker buildx build --builder $(BUILDER) \
		--platform $(PLATFORMS) $(BUILD_ARGS) \
		--provenance=true --sbom=true \
		--output type=oci,dest=$(DIST)/$(IMAGE).multiarch.oci.tar,name=$(LOCAL_REF),rewrite-timestamp=true \
		$(DIR)

# Rebuild from scratch (--no-cache) and compare the platform manifest digest with dist/.
repro: verify-bases builder $(PRE_BUILD)
	@[[ -f $(DIST)/$(IMAGE).oci.tar ]] || { echo "run make build first"; exit 1; }
	@SOURCE_DATE_EPOCH=$(SOURCE_DATE_EPOCH) docker buildx build --builder $(BUILDER) --no-cache -q \
		--platform linux/$(ARCH) $(BUILD_ARGS) --provenance=false --sbom=false \
		--output type=oci,dest=$(DIST)/$(IMAGE).repro.oci.tar,rewrite-timestamp=true \
		$(DIR) >/dev/null
	@a=$$($(TOOLS) scripts/oci-digest.sh $(DIST)/$(IMAGE).oci.tar linux/$(ARCH)); \
	 b=$$($(TOOLS) scripts/oci-digest.sh $(DIST)/$(IMAGE).repro.oci.tar linux/$(ARCH)); \
	 rm -f $(DIST)/$(IMAGE).repro.oci.tar; \
	 if [[ "$$a" == "$$b" ]]; then echo "reproducible: $$a"; else echo "NOT reproducible: $$a != $$b"; exit 1; fi

# Runs in the tools image with a cgr.dev token (chart and image pulls), a kubeconfig holding only
# KUBE_CONTEXT, and host networking (published ports and port-forwards on localhost).
test: require-org
	LOCAL_REF=$(LOCAL_REF) $(TOOLS) --auth --kube --host-net $(DIR)/test.sh

scan:
	@$(TOOLS) grype db update -q >/dev/null || true
	@$(TOOLS) scripts/scan.sh docker:$(LOCAL_REF)
	@$(TOOLS) scripts/scan.sh registry:$(UPSTREAM_IMAGE) linux/$(ARCH)
	@docker pull -q --platform linux/$(ARCH) $(UPSTREAM_IMAGE) >/dev/null
	@for r in $(LOCAL_REF) $(UPSTREAM_IMAGE); do \
		docker image inspect -f '{{.Size}}' $$r | awk -v r=$$r '{printf "size\t%s\t%.1f MB uncompressed\n", r, $$1/1e6}'; done

sbom:
	@mkdir -p $(DIST)
	$(TOOLS) syft -q docker:$(LOCAL_REF) -o spdx-json=$(DIST)/$(IMAGE).spdx.json -o table

all: build sbom scan test

endif

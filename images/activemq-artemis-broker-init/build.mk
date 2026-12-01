# This image is built FROM our broker image (activemq-artemis-broker-kubernetes). The
# docker-container builder can't read the local docker store, so PRE_BUILD unpacks the broker's OCI
# tarball (from `make build IMAGE=activemq-artemis-broker-kubernetes`) into an OCI layout. That
# layout becomes the named build context "broker", pinned by its platform manifest digest.
#
# The digest is read from the tarball, so this works for any Chainguard org and architecture. To
# insist on one exact broker build, set BROKER_DIGEST_<arch> (versions.env, config.mk or the command
# line); the build then fails if the tarball doesn't match.

BROKER_TAR    := dist/activemq-artemis-broker-kubernetes.oci.tar
BROKER_LAYOUT := $(abspath dist/oci-layout/activemq-artemis-broker-kubernetes)
BROKER_PINNED  = $(BROKER_DIGEST_$(ARCH))
# Read once, on first use (after broker-layout has checked the tarball exists).
BROKER_DIGEST  = $(eval BROKER_DIGEST := $(shell [[ -f $(BROKER_TAR) ]] && $(TOOLS) scripts/oci-digest.sh $(BROKER_TAR) linux/$(ARCH)))$(BROKER_DIGEST)

PRE_BUILD = broker-layout

override EXTRA_BUILD_FLAGS += \
	--build-context broker=oci-layout://$(BROKER_LAYOUT)@$(BROKER_DIGEST) \
	--build-arg BASE_NAME=$(BROKER_IMAGE) \
	--build-arg BASE_DIGEST=$(BROKER_DIGEST)

.PHONY: broker-layout
broker-layout:
	@[[ -f $(BROKER_TAR) ]] || { echo "$(BROKER_TAR) missing: run make build IMAGE=activemq-artemis-broker-kubernetes first"; exit 1; }
	@[[ -n "$(BROKER_DIGEST)" ]] || { echo "no linux/$(ARCH) image in $(BROKER_TAR)"; exit 1; }
	@[[ -z "$(BROKER_PINNED)" || "$(BROKER_PINNED)" == "$(BROKER_DIGEST)" ]] || { echo "broker image digest $(BROKER_DIGEST) != pinned BROKER_DIGEST_$(ARCH)=$(BROKER_PINNED)"; exit 1; }
	@rm -rf $(BROKER_LAYOUT) && mkdir -p $(BROKER_LAYOUT) && tar -xf $(BROKER_TAR) -C $(BROKER_LAYOUT)
	@echo "broker base: $(BROKER_IMAGE)@$(BROKER_DIGEST) (OCI layout $(BROKER_LAYOUT))"

# Thin wrapper around Terraform. No VM logic belongs here.
#   make plan  STACK=vms    preview changes and save the plan
#   make apply STACK=vms    apply exactly the plan that was saved
#   make image              build the NixOS base image (needs Docker)

SHELL := /bin/bash
STACK ?= vms

ROOT := $(CURDIR)
DIR  := $(ROOT)/stacks/$(STACK)
PLAN := $(ROOT)/.cache/plans/$(subst /,_,$(STACK)).tfplan

# The provider stages cloud-init ISOs in TMPDIR and reports drift when they
# vanish. /tmp is cleared at boot, so use a persistent private directory.
export TMPDIR := $(ROOT)/.cache/tmp

TF := umask 077 && terraform -chdir=$(DIR)

# NixOS image. NAME must be the image's name in stacks/host/terraform.tfvars.
NAME   ?= nixos2611
IMAGES := $(ROOT)/.cache/images

# Nix runs in a container, so it isn't installed on this computer. The volume
# keeps its downloads, and has the version in its name because it also holds
# Nix itself.
NIX_VERSION := 2.35.6
NIX_IMAGE   := nixos/nix:$(NIX_VERSION)@sha256:b49cb33f3a7e5cf3933ad8774529de0e3807ec5cf54987aa7ccdfb49f2fc55ed
NIX_RUN     := docker run --rm -v local-vm-provisioner-nix-$(NIX_VERSION):/nix
# Never run the builds themselves as root (an empty build-users-group): some
# NixOS build steps would then modify finished packages in the volume.
NIX := nix --extra-experimental-features "nix-command flakes" --option system-features "kvm big-parallel"

.DEFAULT_GOAL := help
.PHONY: help prepare init plan apply destroy output fmt validate image image-lock

help: ## Show this help
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/' | expand -t 12
	@echo "Stacks: $(notdir $(wildcard $(ROOT)/stacks/*))   (current: $(STACK))"

prepare:
	@test -f "$(DIR)/versions.tf" || { echo "Unknown stack: $(STACK)" >&2; exit 1; }
	@umask 077 && mkdir -p "$(ROOT)/state" "$(ROOT)/.cache/plans" "$(TMPDIR)"

init: prepare ## Download the pinned provider
	@$(TF) init

plan: prepare ## Preview changes and save the plan
	@rm -f "$(PLAN)"
	@$(TF) plan -out="$(PLAN)"; status=$$?; [ $$status -eq 0 ] || rm -f "$(PLAN)"; exit $$status

apply: prepare ## Apply the saved plan
	@test -f "$(PLAN)" || { echo "No saved plan. Run: make plan STACK=$(STACK)" >&2; exit 1; }
	@$(TF) apply "$(PLAN)"; status=$$?; rm -f "$(PLAN)"; exit $$status

destroy: prepare ## Destroy everything in the stack (asks first)
	@$(TF) destroy

output: prepare ## Show outputs, such as IP addresses
	@$(TF) output

fmt: ## Format all Terraform files
	@terraform fmt -recursive stacks modules

validate: prepare ## Check the stack's configuration
	@terraform fmt -check -recursive stacks modules
	@$(TF) validate

# The chmod lets Nix's unprivileged build users start the small VM that creates
# the disk image. It changes the container's own /dev/kvm, not this computer's.
image: prepare ## Build the NixOS base image and print its settings
	@[[ "$(NAME)" =~ ^[a-z0-9-]+$$ ]] || { echo "NAME may contain only lowercase letters, digits and hyphens" >&2; exit 1; }
	@test -f "$(ROOT)/nix/flake.lock" || { echo "No nix/flake.lock. Run: make image-lock" >&2; exit 1; }
	@umask 077 && mkdir -p "$(IMAGES)"
	@$(NIX_RUN) --device /dev/kvm -v "$(ROOT)/nix:/src:ro" -v "$(IMAGES):/out" $(NIX_IMAGE) sh -euc '\
		chmod 666 /dev/kvm; \
		out=$$($(NIX) build "path:/src#image" --no-link --print-out-paths --no-update-lock-file -L); \
		cp "$$out"/*.qcow2 "/out/$(NAME).part"; \
		chmod 600 "/out/$(NAME).part"; \
		chown '"$$(id -u):$$(id -g)"' "/out/$(NAME).part"'
	@set -euo pipefail; \
		sum=$$(sha256sum "$(IMAGES)/$(NAME).part" | cut -d" " -f1); \
		file="$(IMAGES)/$(NAME)-$${sum:0:12}.qcow2"; \
		mv "$(IMAGES)/$(NAME).part" "$$file"; \
		printf '\nBuilt %s\nAdd this to "images" in stacks/host/terraform.tfvars:\n\n' "$$file"; \
		printf '  %s = {\n    sha256    = "%s"\n    os_family = "nixos"\n    pool      = "vm-disks"\n  }\n' "$(NAME)" "$$sum"

image-lock: ## Pin the newest NixOS 26.11 revision for new images
	@$(NIX_RUN) -v "$(ROOT)/nix:/src" $(NIX_IMAGE) sh -euc '\
		$(NIX) flake update --flake path:/src --output-lock-file /src/flake.lock; \
		chown '"$$(id -u):$$(id -g)"' /src/flake.lock'

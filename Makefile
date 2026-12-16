# Thin wrapper around Terraform. No VM logic belongs here.
#   make plan  STACK=vms    preview changes and save the plan
#   make apply STACK=vms    apply exactly the plan that was saved

SHELL := /bin/bash
STACK ?= vms

ROOT := $(CURDIR)
DIR  := $(ROOT)/stacks/$(STACK)
PLAN := $(ROOT)/.cache/plans/$(subst /,_,$(STACK)).tfplan

# The provider stages cloud-init ISOs in TMPDIR and reports drift when they
# vanish. /tmp is cleared at boot, so use a persistent private directory.
export TMPDIR := $(ROOT)/.cache/tmp

TF := umask 077 && terraform -chdir=$(DIR)

.DEFAULT_GOAL := help
.PHONY: help prepare init plan apply destroy output fmt validate

help: ## Show this help
	@grep -hE '^[a-z]+:.*## ' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/' | expand -t 12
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

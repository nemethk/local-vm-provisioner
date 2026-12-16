variable "admin_user" {
  description = "Login user created on every VM, with passwordless sudo."
  type        = string
}

variable "ssh_public_key_file" {
  description = "Public key allowed to log in."
  type        = string

  validation {
    condition     = endswith(var.ssh_public_key_file, ".pub") && fileexists(pathexpand(var.ssh_public_key_file))
    error_message = "ssh_public_key_file must be an existing .pub file."
  }
}

variable "vms" {
  description = "Virtual machines, keyed by name. The name is also the hostname."
  type = map(object({
    image     = string
    cpu       = optional(number, 2)
    memory_gb = optional(number, 2)
    disk_gb   = optional(number, 20)
    network   = optional(string, "lab1")
    ip        = optional(string) # static address; omit for DHCP
    pool      = optional(string, "vm-disks")
    packages  = optional(list(string)) # default: see default_packages in main.tf
    autostart = optional(bool, false)
    running   = optional(bool, true)
  }))

  validation {
    condition     = alltrue([for name in keys(var.vms) : can(regex("^[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", name))])
    error_message = "VM names may contain only lowercase letters, digits and hyphens, and must start with a letter."
  }

  validation {
    condition     = alltrue([for vm in var.vms : vm.cpu >= 1 && floor(vm.cpu) == vm.cpu && vm.memory_gb >= 0.5])
    error_message = "cpu must be a whole number of at least 1, and memory_gb at least 0.5."
  }

  validation {
    # A disk smaller than its base image would be cut off and not boot.
    condition     = alltrue([for vm in var.vms : vm.disk_gb >= 10 && floor(vm.disk_gb) == vm.disk_gb])
    error_message = "disk_gb must be a whole number of at least 10."
  }

  validation {
    condition = alltrue([
      for vm in var.vms :
      contains(keys(local.host.images), vm.image) &&
      contains(keys(local.host.networks), vm.network) &&
      contains(keys(local.host.pools), vm.pool)
    ])
    error_message = "Each VM's image, network and pool must exist in stacks/host. Add it there and apply that stack first."
  }

  validation {
    condition = alltrue([
      for vm in var.vms :
      try(local.host.images[vm.image].os_family, "") == "nixos" ? vm.packages == null : true
    ])
    error_message = "NixOS VMs don't support packages: set them in the VM's NixOS configuration."
  }

  validation {
    # Static addresses run from .2 to just below the network's DHCP range.
    condition = alltrue([
      for vm in var.vms : vm.ip == null ? true : contains([
        for n in range(2, local.host.networks[vm.network].dhcp_start) :
        cidrhost(local.host.networks[vm.network].cidr, n)
      ], vm.ip)
    ])
    error_message = "Each static ip must be in its VM's network, from .2 up to just below dhcp_start (for lab1: 192.168.150.2 to 192.168.150.199)."
  }

  validation {
    condition     = length(distinct([for vm in var.vms : vm.ip if vm.ip != null])) == length([for vm in var.vms : vm.ip if vm.ip != null])
    error_message = "Two VMs have the same static ip."
  }
}

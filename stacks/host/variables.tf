variable "networks" {
  description = "NAT networks, keyed by name. Changing an existing network replaces it and disconnects its VMs."
  type = map(object({
    cidr       = string
    dhcp_start = optional(number, 200)
    dhcp_end   = optional(number, 250)
    autostart  = optional(bool, true)
  }))

  validation {
    # The bridge is called "virbr-<name>" and Linux allows 15 characters.
    condition     = alltrue([for name in keys(var.networks) : can(regex("^[a-z][a-z0-9-]{0,8}$", name))])
    error_message = "Network names must be 1-9 characters: lowercase letters, digits and hyphens, starting with a letter."
  }

  validation {
    condition = alltrue([
      for n in var.networks : can(cidrnetmask(n.cidr)) && can(cidrhost(n.cidr, n.dhcp_end)) &&
      n.dhcp_start > 1 && n.dhcp_start <= n.dhcp_end
    ])
    error_message = "Each network needs a valid IPv4 cidr that contains its DHCP range, with 1 < dhcp_start <= dhcp_end."
  }
}

variable "pools" {
  description = "Directory storage pools, keyed by name."
  type = map(object({
    path = string
  }))

  validation {
    condition     = !contains(keys(var.pools), "default")
    error_message = "The pool name \"default\" belongs to libvirt and is not managed here."
  }

  validation {
    condition     = alltrue([for p in var.pools : startswith(p.path, "/") && !endswith(p.path, "/")])
    error_message = "Pool paths must be absolute and must not end with a slash."
  }
}

variable "images" {
  description = "Base cloud images in QCOW2 format, keyed by name. Leave out url for an image built with \"make image\". Never edit an image in use: add a new entry."
  type = map(object({
    url       = optional(string)
    sha256    = optional(string)
    sha512    = optional(string)
    os_family = string
    pool      = string
  }))

  validation {
    condition     = alltrue([for i in var.images : i.url == null ? i.os_family == "nixos" : startswith(i.url, "https://")])
    error_message = "Each image needs an https url. Only NixOS images, built with \"make image\", can leave it out."
  }

  validation {
    condition = alltrue([
      for i in var.images :
      i.sha256 != null ? i.sha512 == null && can(regex("^[0-9a-f]{64}$", i.sha256)) : can(regex("^[0-9a-f]{128}$", i.sha512))
    ])
    error_message = "Each image needs either a sha256 (64 characters) or a sha512 (128 characters), in lowercase, not both."
  }

  validation {
    condition     = alltrue([for i in var.images : contains(["debian", "redhat", "nixos"], i.os_family)])
    error_message = "os_family must be \"debian\" (Debian, Ubuntu), \"redhat\" (Rocky, CentOS) or \"nixos\"."
  }

  validation {
    condition     = alltrue([for i in var.images : contains(keys(var.pools), i.pool)])
    error_message = "Each image must use a pool defined in \"pools\"."
  }
}

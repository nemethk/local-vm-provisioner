variable "name" {
  description = "VM name and hostname."
  type        = string
}

variable "cpu" {
  description = "Number of virtual CPUs."
  type        = number
}

variable "memory_gb" {
  description = "Memory in GiB."
  type        = number
}

variable "disk_gb" {
  description = "OS disk size in GiB. Changing it rebuilds the VM."
  type        = number
}

variable "network" {
  description = "Name of the libvirt network."
  type        = string
}

variable "static_ip" {
  description = "Static IPv4 settings, or null for DHCP. Changing it rebuilds the VM."
  type        = object({ address = string, prefix = number, gateway = string })
  default     = null
}

variable "pool" {
  description = "Storage pool for the VM's disks."
  type        = object({ name = string, path = string })
}

variable "image" {
  description = "Base image the OS disk is built on."
  type        = object({ path = string, os_family = string })
}

variable "admin_user" {
  description = "Login user to create."
  type        = string
}

variable "ssh_public_keys" {
  description = "Public keys allowed to log in."
  type        = list(string)
}

variable "packages" {
  description = "Packages installed on first boot. Ignored on NixOS."
  type        = list(string)
}

variable "autostart" {
  description = "Start the VM when the host boots."
  type        = bool
}

variable "running" {
  description = "Whether the VM should be running."
  type        = bool
}

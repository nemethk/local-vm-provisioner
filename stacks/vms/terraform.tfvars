# Don't put secrets or personal details here: this file is committed to Git.
# Your username and SSH key are set in local.auto.tfvars, which is not.

# Only "image" is required. Defaults: 2 CPUs, 2 GB memory, 20 GB disk,
# network "lab1", pool "vm-disks". See variables.tf for every setting.
#
# Changing image, disk_gb, ip, pool or packages later REBUILDS the VM and erases
# its OS disk. Changing cpu, memory_gb or network only restarts it.
vms = {
  #ubuntu-01 = { image = "ubuntu24" }

  # Examples: remove the leading "# " to use one.

  # Second VM with the defaults:
  # ubuntu-02 = { image = "ubuntu24" }

  # Other operating systems (images: ubuntu24, ubuntu26, debian13, rocky9, rocky10):
  # ubuntu26-01 = { image = "ubuntu26" }
  # debian-01 = { image = "debian13" }
  # rocky9-01 = { image = "rocky9" }
  # rocky10-01 = { image = "rocky10" }

  # Bigger VM on the other network:
  # ubuntu-03 = { image = "ubuntu24", cpu = 4, memory_gb = 4, disk_gb = 40, network = "lab2" }

  # Static IP. lab1: 192.168.150.2 to .199, lab2: 192.168.151.2 to .199.
  # Without "ip", the VM gets an address by DHCP.
  # ubuntu-05 = { image = "ubuntu24", ip = "192.168.150.10" }

  # All settings:
  # ubuntu-04 = {
  #   image     = "ubuntu24" # name from "images" in stacks/host/terraform.tfvars
  #   cpu       = 2
  #   memory_gb = 2
  #   disk_gb   = 20
  #   network   = "lab1" # lab1 or lab2
  #   ip        = "192.168.150.11" # must belong to the network above
  #   pool      = "vm-disks"
  #   packages  = ["qemu-guest-agent", "curl", "git", "htop"] # replaces the default list
  #   autostart = true  # start with the computer
  #   running   = true  # false = keep it shut down
  # }

  # NixOS: build and register the image first, see docs/COMMANDS.md.

  # With the defaults:
  # nixos-01 = { image = "nixos2611" }

  # With your own CPU, memory and disk size:
  # nixos-02 = { image = "nixos2611", cpu = 4, memory_gb = 4, disk_gb = 40, network = "lab2" }

  # With a static IP, from the same ranges as above:
  # nixos-03 = { image = "nixos2611", cpu = 4, memory_gb = 4, network = "lab2", ip = "192.168.151.20" }

  # "packages" can't be used: set them in the VM's NixOS configuration.
}

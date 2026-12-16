# Shared resources used by all VMs.

# NAT networks. dhcp_start and dhcp_end are the last part of the address:
# 200 and 250 mean .200 to .250. Addresses .2 to .199 stay free for static IPs,
# and .1 is the host.
networks = {
  lab1 = { cidr = "192.168.150.0/24", dhcp_start = 200, dhcp_end = 250 }
  lab2 = { cidr = "192.168.151.0/24", dhcp_start = 200, dhcp_end = 250 }
}

pools = {
  vm-disks = { path = "/var/lib/libvirt/vm-disks" }
}

# Each image is downloaded and stored in its pool when you apply this stack.
# To move to a newer release, add a new entry. Don't edit one that VMs use.
# Set sha256 or sha512, copied from the checksum file next to the image:
# SHA256SUMS (Ubuntu), SHA512SUMS (Debian), CHECKSUM (Rocky).
images = {
  ubuntu24 = {
    url       = "https://cloud-images.ubuntu.com/releases/noble/release-20261213/ubuntu-24.04-server-cloudimg-amd64.img"
    sha256    = "ce8aacfc51dca2628edf87901336f21d0443bb9961d8523e727f33d76c2c77e2"
    os_family = "debian"
    pool      = "vm-disks"
  }

  ubuntu26 = {
    url       = "https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-amd64.img"
    sha256    = "3deac6366b7ab3a2f0c60e96292362ec707ea245c8a5d3cbdff02f5afaa6f1c0"
    os_family = "debian"
    pool      = "vm-disks"
  }

  # Use Debian's "generic" image. "nocloud" doesn't include cloud-init.
  debian13 = {
    url       = "https://cloud.debian.org/images/cloud/trixie/20261209-2687/debian-13-generic-amd64-20261209-2687.qcow2"
    sha512    = "57c43b80ddfa1d097bbc97d4cade1b13e6804bbd292e529354a5abe492e43a4f9b215f38ec6229cd517621caa2970fba7905a3df5b7869de26faa42e5ad77795"
    os_family = "debian"
    pool      = "vm-disks"
  }

  rocky9 = {
    url       = "https://dl.rockylinux.org/pub/rocky/9/images/x86_64/Rocky-9-GenericCloud-Base-9.9-20261112.0.x86_64.qcow2"
    sha256    = "4f88f4209de50813d8054ab97309e7169a580206a0c4ea04f375d36c4846d50e"
    os_family = "redhat"
    pool      = "vm-disks"
  }

  rocky10 = {
    url       = "https://dl.rockylinux.org/pub/rocky/10/images/x86_64/Rocky-10-GenericCloud-Base-10.3-20261112.0.x86_64.qcow2"
    sha256    = "68eae06d402c8b19e7dca06e85bdc43a3476089afa3ee20d93d0d43cf9871e9e"
    os_family = "redhat"
    pool      = "vm-disks"
  }

  # NixOS has no official cloud image, so this one is built with "make image",
  # which prints the entry to put here. See docs/COMMANDS.md.
  nixos2611 = {
    sha256    = "0635330f13e395612572d2db6bc8bf439c6f0d4085b95d09ce38d477634795ee"
    os_family = "nixos"
    pool      = "vm-disks"
  }
}

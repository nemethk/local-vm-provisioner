terraform {
  required_version = "~> 1.17.0"

  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.9"
    }
  }

  backend "local" {
    path = "../../state/vms/terraform.tfstate"
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

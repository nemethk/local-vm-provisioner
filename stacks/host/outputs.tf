# Read by the VM stacks through terraform_remote_state.

output "networks" {
  description = "Available networks."
  value = {
    for name, n in libvirt_network.this : name => {
      cidr       = var.networks[name].cidr
      dhcp_start = var.networks[name].dhcp_start
    }
  }
}

output "pools" {
  description = "Available storage pools."
  value       = { for name, p in libvirt_pool.this : name => { path = var.pools[name].path } }
}

output "images" {
  description = "Available base images."
  value = {
    for name, v in libvirt_volume.image : name => {
      path      = v.path
      os_family = var.images[name].os_family
    }
  }
}

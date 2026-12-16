# Networks, pools and images come from the host stack, which is applied first.
data "terraform_remote_state" "host" {
  backend = "local"

  config = {
    path = "${path.root}/../../state/host/terraform.tfstate"
  }
}

locals {
  host = data.terraform_remote_state.host.outputs

  # Changing this rebuilds every VM that doesn't set its own packages.
  # NixOS VMs ignore it: their packages come from the image.
  default_packages = ["qemu-guest-agent", "curl", "git"]
}

module "vm" {
  source   = "../../modules/vm"
  for_each = var.vms

  name      = each.key
  cpu       = each.value.cpu
  memory_gb = each.value.memory_gb
  disk_gb   = each.value.disk_gb
  packages  = each.value.packages != null ? each.value.packages : local.default_packages
  autostart = each.value.autostart
  running   = each.value.running

  network = each.value.network
  pool    = { name = each.value.pool, path = local.host.pools[each.value.pool].path }
  image   = local.host.images[each.value.image]

  # The host is always address .1: gateway and DNS server of each network.
  static_ip = each.value.ip == null ? null : {
    address = each.value.ip
    prefix  = tonumber(split("/", local.host.networks[each.value.network].cidr)[1])
    gateway = cidrhost(local.host.networks[each.value.network].cidr, 1)
  }

  admin_user      = var.admin_user
  ssh_public_keys = [trimspace(file(pathexpand(var.ssh_public_key_file)))]
}

output "vms" {
  description = "How to reach each VM. An empty list means it is stopped or has no address yet."
  value = {
    for name, vm in module.vm : name => {
      ip  = vm.ip_addresses
      ssh = [for ip in vm.ip_addresses : "ssh ${var.admin_user}@${ip}"]
    }
  }
}

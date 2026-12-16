output "ip_addresses" {
  description = "The static IPv4 address, or the addresses from the network's DHCP leases."
  value = var.static_ip != null ? [var.static_ip.address] : distinct(flatten([
    for nic in data.libvirt_domain_interface_addresses.this.interfaces :
    [for a in nic.addrs : a.addr if a.type == "ipv4"]
  ]))
}

output "mac" {
  description = "MAC address of the network interface."
  value       = local.mac
}

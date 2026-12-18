locals {
  # Stable address derived from the name (52:54:00 is the QEMU/KVM prefix).
  mac = format("52:54:00:%s", join(":", regexall("..", substr(md5(var.name), 0, 6))))

  admin_group = { debian = "sudo", redhat = "wheel", nixos = "wheel" }[var.image.os_family]

  # NixOS has its own template. Keep them separate: any change to the text of a
  # template rebuilds every VM that uses it.
  user_data_template = var.image.os_family == "nixos" ? "user-data-nixos" : "user-data"

  user_data = templatefile("${path.module}/templates/${local.user_data_template}.yaml.tftpl", {
    hostname        = var.name
    admin_user      = var.admin_user
    admin_group     = local.admin_group
    ssh_public_keys = var.ssh_public_keys
    packages        = var.packages
  })

  # On NixOS, cloud-init ignores this. The static-address service in
  # nix/base.nix reads it instead, so keep the two in step.
  network_config = templatefile("${path.module}/templates/network-config.yaml.tftpl", {
    mac       = local.mac
    os_family = var.image.os_family
    static_ip = var.static_ip
  })

  # Built from names rather than resource attributes. If the cloud-init ISO is
  # ever regenerated, the VM's own definition then stays unchanged.
  disk_file = "${var.name}.qcow2"
  seed_file = "${var.name}-cloudinit.iso"
}

# Cloud-init applies most settings only on first boot, and the provider cannot
# update volumes in place. A change to any of these therefore rebuilds the VM
# and its OS disk, which is visible in the plan.
resource "terraform_data" "rebuild" {
  input = {
    disk_gb        = var.disk_gb
    image          = var.image.path
    pool           = var.pool.name
    user_data      = local.user_data
    network_config = local.network_config
  }
}

resource "libvirt_volume" "disk" {
  name     = local.disk_file
  pool     = var.pool.name
  capacity = var.disk_gb * 1024 * 1024 * 1024

  target = {
    format = { type = "qcow2" }
  }

  backing_store = {
    path   = var.image.path
    format = { type = "qcow2" }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.rebuild]
  }
}

resource "libvirt_cloudinit_disk" "seed" {
  name           = var.name
  user_data      = local.user_data
  network_config = local.network_config

  meta_data = yamlencode({
    instance-id    = "${var.name}-${substr(sha256("${local.user_data}${local.network_config}"), 0, 8)}"
    local-hostname = var.name
  })
}

resource "libvirt_volume" "seed" {
  name = local.seed_file
  pool = var.pool.name

  target = {
    format = { type = "iso" }
  }

  create = {
    content = { url = libvirt_cloudinit_disk.seed.path }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.rebuild]
  }
}

resource "libvirt_domain" "this" {
  name        = var.name
  description = "Managed by Terraform (local-vm-provisioner)"
  type        = "kvm"
  vcpu        = var.cpu
  memory      = floor(var.memory_gb * 1024)
  memory_unit = "MiB"
  autostart   = var.autostart
  running     = var.running

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    boot_devices = [{ dev = "hd" }]
  }

  cpu = {
    mode = "host-passthrough"
  }

  # ACPI is needed for a clean shutdown.
  features = {
    acpi = true
    apic = {}
  }

  devices = {
    disks = [
      {
        device = "disk"
        driver = { name = "qemu", type = "qcow2", discard = "unmap" }
        source = { file = { file = "${var.pool.path}/${local.disk_file}" } }
        target = { dev = "vda", bus = "virtio" }
      },
      {
        device    = "cdrom"
        driver    = { name = "qemu", type = "raw" }
        source    = { file = { file = "${var.pool.path}/${local.seed_file}" } }
        target    = { dev = "sda", bus = "sata" }
        read_only = true
      },
    ]

    interfaces = [{
      mac    = { address = local.mac }
      model  = { type = "virtio" }
      source = { network = { network = var.network } }
      # A static address never appears in the DHCP leases, so don't wait for it.
      wait_for_ip = var.static_ip != null ? null : {
        source  = "lease"
        timeout = 300
      }
    }]

    # libvirt reports the mode only while the VM runs. Setting it on a stopped VM
    # makes the provider fail with "inconsistent result after apply".
    channels = [{
      source = { unix = { mode = var.running ? "bind" : null } }
      target = { virt_io = { name = "org.qemu.guest_agent.0" } }
    }]

    # Text console: virsh -c qemu:///system console <name>
    # Without a source, libvirt uses a pty.
    consoles = [{
      target = { type = "serial", port = 0 }
    }]

    # Without a video card, Debian 13 and Rocky 9 and 10 restart forever in their
    # bootloader. All VMs have one, so that they stay the same.
    videos = [{
      model = { type = "vga" }
    }]

    rngs = [{
      model   = "virtio"
      backend = { random = "/dev/urandom" }
    }]
  }

  # Ask the guest to shut down before forcing it off.
  update  = { shutdown = { timeout = 60 } }
  destroy = { shutdown = { timeout = 60 } }

  # The paths above are plain strings, so state the dependency explicitly.
  depends_on = [libvirt_volume.disk, libvirt_volume.seed]

  lifecycle {
    replace_triggered_by = [terraform_data.rebuild]
  }
}

data "libvirt_domain_interface_addresses" "this" {
  domain = libvirt_domain.this.name
  source = "lease"

  depends_on = [libvirt_domain.this]
}

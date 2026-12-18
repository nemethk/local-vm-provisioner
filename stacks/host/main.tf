resource "libvirt_network" "this" {
  for_each = var.networks

  name      = each.key
  autostart = each.value.autostart

  bridge = {
    name = "virbr-${each.key}"
  }

  forward = {
    mode = "nat"
  }

  ips = [{
    address = cidrhost(each.value.cidr, 1)
    netmask = cidrnetmask(each.value.cidr)
    dhcp = {
      ranges = [{
        start = cidrhost(each.value.cidr, each.value.dhcp_start)
        end   = cidrhost(each.value.cidr, each.value.dhcp_end)
      }]
    }
  }]
}

resource "libvirt_pool" "this" {
  for_each = var.pools

  name = each.key
  type = "dir"

  target = {
    path = each.value.path
  }

  create = {
    build     = true
    start     = true
    autostart = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

locals {
  # Ubuntu, Rocky and CentOS publish SHA256 checksums, Debian publishes SHA512.
  image_checksums = { for name, image in var.images : name => coalesce(image.sha256, image.sha512) }

  # The checksum is part of the file name, so editing an image forces a
  # replacement, which prevent_destroy then blocks. Replacing a base image
  # would break every VM disk built on it.
  # "make image" saves locally built images under the same name.
  # The path is relative so that moving the repository changes nothing.
  image_files = {
    for name, image in var.images :
    name => "${path.root}/../../.cache/images/${name}-${substr(local.image_checksums[name], 0, 12)}.qcow2"
  }
}

# Terraform has no built-in checksum check for uploads, so download and verify
# the image before handing it to libvirt.
resource "terraform_data" "image_download" {
  for_each = var.images

  triggers_replace = [each.value.url, local.image_checksums[each.key]]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-euo", "pipefail", "-c"]
    environment = {
      NAME     = each.key
      URL      = each.value.url == null ? "" : each.value.url
      CHECKSUM = local.image_checksums[each.key]
      SUM_TOOL = each.value.sha256 != null ? "sha256sum" : "sha512sum"
      FILE     = local.image_files[each.key]
    }
    command = <<-EOT
      mkdir -p "$(dirname "$FILE")"
      if [[ -f "$FILE" ]] && echo "$CHECKSUM  $FILE" | "$SUM_TOOL" --check --status; then
        echo "Image already downloaded."
        exit 0
      fi
      if [[ -z "$URL" ]]; then
        echo "No local image matches this name and checksum. Run: make image NAME=$NAME" >&2
        exit 1
      fi
      curl --fail --silent --show-error --location --output "$FILE.part" "$URL"
      echo "$CHECKSUM  $FILE.part" | "$SUM_TOOL" --check
      mv "$FILE.part" "$FILE"
    EOT
  }
}

resource "libvirt_volume" "image" {
  for_each = var.images

  # AppArmor lets libvirt read backing files by extension: keep ".qcow2".
  name = "base-${each.key}.qcow2"
  pool = libvirt_pool.this[each.value.pool].name

  target = {
    format = { type = "qcow2" }
  }

  create = {
    content = { url = local.image_files[each.key] }
  }

  depends_on = [terraform_data.image_download]

  lifecycle {
    prevent_destroy = true
  }
}

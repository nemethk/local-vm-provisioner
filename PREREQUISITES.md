# Prerequisites

How to prepare a computer for this project. Do this once, then continue with
[First use](README.md#first-use) in the README.

Written for Linux Mint 22.3 and Ubuntu 24.04 on an x86-64 computer. You need `sudo` rights
and an internet connection.

| You need | For | Step |
|---|---|---|
| A processor with virtualization turned on | Running VMs | [1](#1-check-hardware-virtualization) |
| QEMU/KVM and libvirt | Running VMs | [2](#2-install-qemukvm-and-libvirt) |
| Membership of the `libvirt` and `kvm` groups | Managing VMs without `sudo` | [3](#3-allow-your-user-to-manage-vms) |
| Terraform 1.17, `make` and `curl` | The commands of this project | [4](#4-install-terraform-make-and-curl) |
| An SSH key | Logging in to the VMs | [5](#5-create-an-ssh-key) |
| Docker | Only to build the NixOS image | [Optional](#optional) |
| Nested virtualization | Only for VMs that run VMs themselves | [Optional](#optional) |

## 1. Check hardware virtualization

```bash
sudo apt update
sudo apt install -y cpu-checker
sudo kvm-ok
```

Expected:

```
INFO: /dev/kvm exists
KVM acceleration can be used
```

If it says that KVM can't be used, turn on virtualization in the BIOS/UEFI settings (Intel
VT-x, or AMD-V, also called SVM), then restart and check again.

## 2. Install QEMU/KVM and libvirt

```bash
sudo apt install -y qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients
sudo systemctl enable --now libvirtd
```

| Package | Purpose |
|---|---|
| `qemu-system-x86` | Runs the virtual machines. Older guides call it `qemu-kvm` |
| `qemu-utils` | Disk image tools, such as `qemu-img` |
| `libvirt-daemon-system` | The libvirt service and its system configuration |
| `libvirt-clients` | `virsh` and `virt-host-validate` |

## 3. Allow your user to manage VMs

```bash
sudo usermod -aG libvirt,kvm "$USER"
```

**Log out and log in again** for this to take effect. To continue in the current terminal
without logging out, run `newgrp libvirt`. It affects only that terminal, and opens a new
shell, so run it by itself rather than pasting it together with other commands.

**Add only users you trust.** Members of the `libvirt` group can control the system's VMs
without a password, which in practice gives them root access to the computer.

## 4. Install Terraform, make and curl

```bash
sudo apt install -y make curl unzip
```

The project needs Terraform 1.17. Newer minor versions, such as 1.18, are refused. This
downloads it, checks it and installs it. It stops at the first error:

```bash
mkdir -p ~/Downloads/terraform && cd ~/Downloads/terraform &&
curl -fLO https://releases.hashicorp.com/terraform/1.17.3/terraform_1.17.3_linux_amd64.zip &&
curl -fLO https://releases.hashicorp.com/terraform/1.17.3/terraform_1.17.3_SHA256SUMS &&
sha256sum --check --ignore-missing terraform_1.17.3_SHA256SUMS &&
unzip -o terraform_1.17.3_linux_amd64.zip terraform &&
sudo install -m 0755 terraform /usr/local/bin/terraform
```

If you already use a version manager such as `tfenv`, install 1.17 with that instead.

## 5. Create an SSH key

The public key goes onto every VM, and the private key stays on your computer. Skip this if
you already have a key you want to use:

```bash
ls ~/.ssh/*.pub
```

Otherwise, create one and choose a passphrase:

```bash
ssh-keygen -t ed25519
```

## 6. Check the installation

Run these without `sudo`, which also confirms that step 3 worked:

```bash
id -nG
virt-host-validate qemu
systemctl is-active libvirtd.socket
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
terraform version
```

| Command | Expected |
|---|---|
| `id -nG` | The list contains `libvirt` and `kvm` |
| `virt-host-validate` | The `/dev/kvm` lines say `PASS`, and no line says `FAIL`. A `WARN` for the cgroup `devices` controller or for secure guest support is normal |
| `systemctl is-active` | `active`. `libvirtd` itself can be `inactive`: it stops after two minutes without use and starts again when something connects |
| `virsh list` | A list of VMs, empty on a new installation, and no permission error |
| `virsh net-list` | `default` is `active`, with autostart `yes` |
| `terraform version` | `Terraform v1.17` and any patch version |

The `default` network and storage pool belong to libvirt. This project doesn't use them: it
creates its own networks and its own pool, `vm-disks`.

**Continue with [First use](README.md#first-use) in the README.**

## Optional

### Docker, to build the NixOS image

Follow [Docker's instructions for Ubuntu](https://docs.docker.com/engine/install/ubuntu/),
which also work on Linux Mint. Your user must be able to run `docker` without `sudo`, which
also gives it root access to the computer. Check with:

```bash
docker version --format '{{.Server.Version}}'
```

Expected: a version number.

### Nested virtualization, for VMs that run VMs

Needed for software such as Kata Containers. To check it on Intel or AMD:

```bash
cat /sys/module/kvm_{intel,amd}/parameters/nested 2>/dev/null
```

Expected: `Y` or `1`. Inside such a VM, `/dev/kvm` must exist.

### Other useful tools

This project doesn't need them:

```bash
sudo apt install -y virt-manager virt-viewer virtinst guestfs-tools libosinfo-bin \
    cloud-image-utils ovmf swtpm swtpm-tools virtiofsd
```

| Package | Purpose |
|---|---|
| `virt-manager` | Graphical VM manager |
| `virt-viewer` | Shows a VM's graphical screen |
| `virtinst` | Creates VMs from the command line (`virt-install`) |
| `guestfs-tools` | Inspects and changes disk images (`virt-customize`) |
| `libosinfo-bin` | Lists known operating systems (`osinfo-query os`) |
| `cloud-image-utils` | Creates cloud-init ISOs by hand (`cloud-localds`) |
| `ovmf` | UEFI firmware for VMs |
| `swtpm`, `swtpm-tools` | Emulated TPM, needed by Windows 11 for example |
| `virtiofsd` | Shares host folders with VMs |

Don't use `virt-manager` to change or delete VMs that this project created: Terraform would
undo it.

## If something goes wrong

| Problem | Solution |
|---|---|
| `kvm-ok` says KVM can't be used | Turn on virtualization in the BIOS/UEFI settings, then restart |
| `virsh` reports a permission error for `libvirt-sock` | Log out and in again, then check that `id -nG` lists `libvirt` |
| `virsh` can't connect to libvirt | `sudo systemctl enable --now libvirtd.socket`, then read `sudo journalctl -u libvirtd -n 50` |
| `virsh list` doesn't show VMs that exist | Include `-c qemu:///system`. Without it, `virsh` shows only your user's own VMs |
| The `default` network is `inactive` | Only a problem for VMs that use it. `virsh -c qemu:///system net-start default`, then `virsh -c qemu:///system net-autostart default` |
| `Unsupported Terraform Core version` | Install Terraform 1.17: see [step 4](#4-install-terraform-make-and-curl) |

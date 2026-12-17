# Prerequisites: install QEMU/KVM and libvirt

How to prepare a computer to run virtual machines with this project. Do this
once, before "First use" in the [README](README.md).

Written for Linux Mint 22.3 and Ubuntu 24.04 on an x86-64 computer. You need
`sudo` rights and an internet connection.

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

If it says that KVM can't be used, turn on virtualization in the BIOS/UEFI
settings (Intel VT-x, or AMD-V, also called SVM), then restart and check again.

## 2. Install the packages

```bash
sudo apt install -y \
    qemu-system-x86 \
    qemu-utils \
    libvirt-daemon-system \
    libvirt-clients \
    virtinst \
    virt-manager \
    virt-viewer \
    ovmf \
    swtpm \
    swtpm-tools \
    virtiofsd \
    cloud-image-utils \
    guestfs-tools \
    libosinfo-bin
```

| Package | Purpose |
|---|---|
| `qemu-system-x86` | Runs the virtual machines. Older guides call it `qemu-kvm` |
| `qemu-utils` | Disk image tools, such as `qemu-img` |
| `libvirt-daemon-system` | The libvirt service and its system configuration |
| `libvirt-clients` | `virsh` and `virt-host-validate` |
| `virtinst` | Creates VMs from the command line (`virt-install`) |
| `virt-manager` | Graphical VM manager |
| `virt-viewer` | Shows a VM's graphical screen |
| `ovmf` | UEFI firmware for VMs |
| `swtpm`, `swtpm-tools` | Emulated TPM, needed by Windows 11 for example |
| `virtiofsd` | Shares host folders with VMs |
| `cloud-image-utils` | Creates cloud-init ISOs by hand (`cloud-localds`) |
| `guestfs-tools` | Inspects and changes disk images (`virt-customize`) |
| `libosinfo-bin` | Lists known operating systems (`osinfo-query os`) |

## 3. Enable the libvirt service

```bash
sudo systemctl enable --now libvirtd
```

## 4. Allow your user to manage VMs

```bash
sudo usermod -aG libvirt,kvm "$USER"
```

**Log out and log in again** for this to take effect. To continue in the current
terminal without logging out, run `newgrp libvirt`. It affects only that
terminal, and opens a new shell, so run it by itself rather than pasting it
together with other commands.

Members of the `libvirt` group can control the system's VMs without a password,
which in practice gives them root access to the computer. Add only users you
trust.

## 5. Check the installation

Run these without `sudo`, which also confirms that step 4 worked.

**Group membership**

```bash
id -nG
```

Expected: the list contains `libvirt` and `kvm`.

**Virtualization host**

```bash
virt-host-validate qemu
```

Expected: the `/dev/kvm` lines say `PASS`, and no line says `FAIL`. A `WARN` for
the cgroup `devices` controller or for secure guest support is normal.

**Libvirt service**

```bash
systemctl is-active libvirtd.socket
```

Expected: `active`. Check the socket, not `libvirtd` itself: the service stops
after two minutes without use and starts again when something connects, so
`inactive` is normal for it.

**Access to libvirt**

```bash
virsh -c qemu:///system list --all
```

Expected: a list of VMs, empty on a new installation, and no permission error.

**Networks**

```bash
virsh -c qemu:///system net-list --all
```

Expected: `default` is listed as `active`, with autostart `yes`.

**Storage pools**

```bash
virsh -c qemu:///system pool-list --all
```

The list can be empty on a new installation: the `default` pool may not exist
until you first open virt-manager. This project doesn't need it, because it
creates its own pool, `vm-disks`.

If `default` is listed, this shows where it stores its files:

```bash
virsh -c qemu:///system pool-dumpxml default | grep '<path>'
```

Expected: `<path>/var/lib/libvirt/images</path>`

## If something goes wrong

| Problem | Solution |
|---|---|
| `kvm-ok` says KVM can't be used | Turn on virtualization in the BIOS/UEFI settings, then restart |
| `virsh` reports a permission error for `libvirt-sock` | Log out and in again, then check that `id -nG` lists `libvirt` |
| `virsh` can't connect to libvirt | `sudo systemctl enable --now libvirtd.socket`, then read `sudo journalctl -u libvirtd -n 50` |
| `virsh list` doesn't show VMs that exist | Include `-c qemu:///system`. Without it, `virsh` shows only your user's own VMs |
| The `default` network is `inactive` | `virsh -c qemu:///system net-start default`, then `virsh -c qemu:///system net-autostart default` |

## Next step

The project also needs Terraform 1.17, `make` and `curl`, and Docker if you want
to build the NixOS image. Continue with "First use" in the [README](README.md).

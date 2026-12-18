# Commands, step by step

Every command with its check and expected result. Run everything from the project folder:

```bash
cd ~/DevOps/GIT/local-vm-provisioner
```

| I want to | Go to |
|---|---|
| Add, change, stop or delete a VM | [Everyday use](#everyday-use) |
| Set up this project for the first time | [First installation](#first-installation) |
| Try another operating system | [Other operating systems](#other-operating-systems) |
| Build the NixOS image and use it | [NixOS](#nixos) |
| Add a newer image | [Add an image](#add-an-image) |
| Remove an old address from the DHCP list | [Clean up an old DHCP lease](#clean-up-an-old-dhcp-lease-optional) |
| Find out why something doesn't work | [If something goes wrong](#if-something-goes-wrong) |

**Read every plan.** `make plan` only shows changes and saves them. `make apply` runs exactly
that saved plan **without asking again**. Stop if a plan says `must be replaced` or `destroy`
and you didn't expect it: for a VM, it means its OS disk will be erased.

`virsh` commands here only read information, unless marked.

## Everyday use

| Task | Edit | Then run |
|---|---|---|
| Add, change or remove a VM | `stacks/vms/terraform.tfvars` | `make plan STACK=vms`, read it, `make apply STACK=vms` |
| Add a network, pool or image | `stacks/host/terraform.tfvars` | `make plan STACK=host`, read it, `make apply STACK=host` |
| Show IP addresses | | `make output STACK=vms` |
| List all commands | | `make` |

### Stop or start a VM

Set `running = false` on its line to switch it off and keep its disk, or `running = true` to
start it. Then plan and apply.

Starting a stopped VM can end with the error `Provider produced inconsistent result after
apply` and `.id: was null`. It is a provider bug, and the VM does start. Check with
`make plan STACK=vms`: it must say `No changes`.

### Delete one VM

Example: `ubuntu-02`. **This erases its disk.**

1. In `stacks/vms/terraform.tfvars`, delete the `ubuntu-02` line or put `#` in front of it.
2. Preview:

   ```bash
   make plan STACK=vms
   ```

   Expected: `Plan: 0 to add, 0 to change, 5 to destroy.` Every item must start with
   `module.vm["ubuntu-02"]`. If another VM is listed, don't apply.

3. Delete it and check:

   ```bash
   make apply STACK=vms
   virsh list --all
   virsh vol-list vm-disks
   ```

   Expected: `ubuntu-02` and its two files are gone. The other VMs are unchanged.

Don't delete VMs with `virsh undefine` or virt-manager: Terraform would create them again on
the next apply.

### Delete all VMs

**This erases all their disks:**

```bash
make destroy STACK=vms
```

Terraform lists what it will delete and asks you to type `yes`. The networks, pool and base
images stay. Check the result:

```bash
virsh list --all
virsh vol-list vm-disks
```

Expected: no VMs from the settings file, and only `base-` files in the pool.

## First installation

Follow these steps in order. If one fails, stop there and keep the output.

### 1. Set up your shell

The `make` commands don't need this. It is for `virsh` and `ssh`, which don't read your
settings files.

**Make `virsh` show the system VMs.** Add this line to `~/.bashrc`, then open a new terminal:

```bash
export LIBVIRT_DEFAULT_URI=qemu:///system
```

**Set the login for `ssh`.** Add this to `~/.ssh/config`, with your username and the private
key that matches the public key you will use for the VMs:

```
Host 192.168.150.* 192.168.151.*
    User your-username
    IdentityFile ~/.ssh/id_ed25519
```

These are the addresses of `lab1` and `lab2`. If you add a network, add its addresses to the
`Host` line.

**Check:**

```bash
virsh uri
ssh -G 192.168.150.200 | grep -E '^(user|identityfile) '
```

Expected: `qemu:///system`, then your username and private key.

### 2. Check your computer

First install QEMU/KVM and libvirt, and check them, with
[PREREQUISITES.md](../PREREQUISITES.md).

**Is anything in the way?**

```bash
virsh list --all
virsh net-list --all
virsh pool-list --all
ip route | grep -E '192\.168\.15[01]\.' || echo "free"
ls -d /var/lib/libvirt/vm-disks
```

Expected: no `ubuntu-01`, `lab1`, `lab2` or `vm-disks` in the lists, then `free` and
`No such file or directory`. If one of them already exists, stop: something else created it.

**Is there enough space, and is your SSH key there?**

```bash
df -h /var/lib/libvirt .
free -h
ls ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub    # use your own key's name
```

Expected: enough free disk space, at least 2 GB of available memory, and both key files.

### 3. Create your settings files

`-n` keeps files that already exist:

```bash
cp -n stacks/host/terraform.tfvars.example stacks/host/terraform.tfvars
cp -n stacks/vms/terraform.tfvars.example stacks/vms/terraform.tfvars
cp -n stacks/vms/local.auto.tfvars.example stacks/vms/local.auto.tfvars
```

Set your username and public key in `stacks/vms/local.auto.tfvars`. In
`stacks/host/terraform.tfvars`, remove the images you don't need, but keep `ubuntu24` for the
first VM. All seven together are about 5 GB.

### 4. Create the shared resources

This creates the networks `lab1` and `lab2`, the pool `vm-disks` and the base images.

**Prepare and preview:**

```bash
make init STACK=host
make validate STACK=host
make plan STACK=host
```

Expected: `Success! The configuration is valid.`, then
`Plan: 17 to add, 0 to change, 0 to destroy.` It is 2 fewer for each image you removed.

**Create.** This downloads the images, up to 1.3 GB each:

```bash
make apply STACK=host
```

Expected: `Apply complete!`, with the same number of resources added.

**Check the networks:**

```bash
virsh net-list --all
virsh net-dumpxml lab1
virsh net-dumpxml lab2
ip -br addr show virbr-lab1
ip -br addr show virbr-lab2
```

Expected: both networks are `active` with autostart `yes`. The XML shows `forward mode='nat'`
and the DHCP range `.200` to `.250`. The interfaces have `192.168.150.1` and `192.168.151.1`.
They show `DOWN` until a VM uses them.

**Check the pool and the images:**

```bash
virsh pool-list --all
virsh pool-info vm-disks
virsh vol-list vm-disks
```

Expected: the pool is `running` with autostart `yes`, and it has one `base-<image>.qcow2` for
each image.

**Check that nothing is left to change:**

```bash
make plan STACK=host
```

Expected: `No changes.`

### 5. Create the first VM

This creates `ubuntu-01`.

**Prepare and preview:**

```bash
make init STACK=vms
make validate STACK=vms
make plan STACK=vms
```

Expected: `Plan: 5 to add, 0 to change, 0 to destroy.`

**Create.** This waits up to 5 minutes for the VM to get an IP address:

```bash
make apply STACK=vms
```

**Check it from your computer:**

```bash
virsh list --all
virsh dominfo ubuntu-01
virsh domblklist ubuntu-01
virsh domiflist ubuntu-01
virsh domifaddr ubuntu-01
virsh net-dhcp-leases lab1
virsh vol-list vm-disks
virsh vol-dumpxml ubuntu-01.qcow2 --pool vm-disks | grep -A 2 backingStore
```

Expected:

- `ubuntu-01` is `running` with 2 CPUs and 2097152 KiB (2 GB) of memory
- two disks: `vda` (`ubuntu-01.qcow2`) and `sda` (`ubuntu-01-cloudinit.iso`)
- one interface on `lab1`, with an address from `192.168.150.200` to `.250`
- the pool now also holds the VM's disk and cloud-init ISO
- the VM's disk is based on `base-ubuntu24.qcow2`

**Log in:**

```bash
make output STACK=vms
ssh <IP>
```

**Check it from inside the VM:**

```bash
cloud-init status --wait --long
hostname
df -h /
systemctl is-active qemu-guest-agent
exit
```

Expected: `status: done` with no errors, hostname `ubuntu-01`, a disk of about 20 GB, and
`active`.

**Back on your computer, ask the guest agent:**

```bash
virsh domifaddr ubuntu-01 --source agent
virsh guestinfo ubuntu-01 --os
```

Expected: the VM's addresses and Ubuntu 24.04 as its operating system.

**Check that nothing is left to change:**

```bash
make plan STACK=vms
```

Expected: `No changes.`

### 6. Test a restart of your computer

VMs don't start with the computer unless you set `autostart = true`. Restart it, then run:

```bash
cd ~/DevOps/GIT/local-vm-provisioner
virsh net-list --all
virsh pool-list --all
virsh list --all
```

Expected: `lab1`, `lab2` and `vm-disks` started by themselves, and `ubuntu-01` is `shut off`.

```bash
make plan STACK=host
make plan STACK=vms
```

Expected: `host` shows `No changes.` For `vms`, `ubuntu-01` is `updated in-place` to start it
again. Nothing may be created, replaced or destroyed.

```bash
make apply STACK=vms
make plan STACK=vms
```

Expected: the VM runs again, and the second plan says `No changes.` The apply can end with the
error described in [Stop or start a VM](#stop-or-start-a-vm).

## Other operating systems

Create one VM at a time, so a problem is easy to place. Add one of these lines to
`stacks/vms/terraform.tfvars`:

```hcl
ubuntu26-01 = { image = "ubuntu26" }
debian-01   = { image = "debian13" }
rocky9-01   = { image = "rocky9" }
rocky10-01  = { image = "rocky10" }
centos9-01  = { image = "centos9" }
centos10-01 = { image = "centos10" }
```

```bash
make fmt
make validate STACK=vms
make plan STACK=vms
```

Expected: `5 to add` for each new VM, and nothing else.

```bash
make apply STACK=vms
make output STACK=vms
ssh <IP>
```

Inside the VM:

```bash
cat /etc/os-release
cloud-init status --wait --long
systemctl is-active qemu-guest-agent
ip -br addr
exit
```

Expected: the right operating system, `status: done` with no errors, `active`, and the VM's
address.

## NixOS

Build the base image once, then create NixOS VMs like any other. The
[shared resources](#4-create-the-shared-resources) must exist first.

**1. Check that Docker and KVM are ready**

```bash
docker version --format '{{.Server.Version}}'
ls -l /dev/kvm
df -h . /var/lib/docker
```

Expected: a version number, the `/dev/kvm` device, and at least 20 GB free.

**2. Pin the NixOS version** (only the first time, or to get newer packages)

```bash
make image-lock
cat nix/flake.lock
```

Expected: `nix/flake.lock` exists and contains a `rev`. Commit this file: it
decides exactly which packages go into the image.

**3. Build the image** (downloads a few GB the first time)

```bash
make image
ls -lh .cache/images/
qemu-img info .cache/images/nixos2611-*.qcow2
```

Expected: it prints a `nixos2611 = { ... }` entry. The image's `virtual size`
must be below 10 GiB, the smallest disk a VM can have.

**4. Register the image.** Copy the printed entry into `images` in
`stacks/host/terraform.tfvars`, replacing the example in comments. Then:

```bash
make fmt
make validate STACK=host
make plan STACK=host
```

Expected: `Plan: 2 to add, 0 to change, 0 to destroy.` **If anything is replaced
or destroyed, don't apply.**

```bash
make apply STACK=host
virsh vol-list vm-disks
```

Expected: `base-nixos2611.qcow2` is listed.

**5. Check that your existing VMs are unaffected**, before you add a NixOS VM:

```bash
make validate STACK=vms
make plan STACK=vms
```

Expected: `No changes.` A stopped VM may show that it will be started.

**6. Create two VMs**, one with DHCP and one with a static address. Two, so you
can also check that they don't share identities. Add to
`stacks/vms/terraform.tfvars`:

```hcl
nixos-01 = { image = "nixos2611" }
nixos-02 = { image = "nixos2611", ip = "192.168.150.20" }
```

```bash
make plan STACK=vms
make apply STACK=vms
make output STACK=vms
```

Expected: `10 to add`, then an address for each VM. Terraform doesn't wait for
`nixos-02`, because its address is static: allow it a minute.

**7. Check each VM**

```bash
ssh <IP>
```

Inside the VM:

```bash
nixos-version
hostname
systemctl is-active cloud-init-local cloud-init cloud-config cloud-final qemu-guest-agent
systemctl --failed
sudo -n true && echo "sudo works"
df -h /
ip -br -4 addr
ip route
curl -sI https://nixos.org | head -n 1
journalctl -b -u static-address -o cat
cat /etc/machine-id
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
sudo reboot
```

Expected:

- version 26.11, the VM's name, `active` five times, no failed units,
  `sudo works`, and a disk of about 20 GB
- one address besides `lo`: from `.200` to `.250` on `nixos-01`, and exactly
  `192.168.150.20/24` on `nixos-02`
- a default route via `192.168.150.1`, and an HTTP status line, which shows that
  DNS works
- `No static address: using DHCP.` on `nixos-01`, and
  `Static address: 192.168.150.20/24` on `nixos-02`
- a machine ID and SSH key fingerprint that are **different** on the two VMs

After the reboot, log in again and check `hostname`, `sudo -n true` and
`ip -br -4 addr` once more.

Use `systemctl` as above rather than `cloud-init status`, which isn't adapted to
NixOS.

If you can't log in, read the boot messages with `virsh console nixos-01`
(leave with Ctrl+]). Restarting the VM while the console is open shows
everything, including cloud-init.

**8. Check that nothing is left to change**

```bash
make plan STACK=vms
```

Expected: `No changes.`

### Build a newer image later

Use a new name, because an image in use can't be
replaced:

```bash
make image-lock
make image NAME=nixos2611-jan
```

### Free the space used by Nix

It is downloaded again for the next build:

```bash
docker volume ls --filter name=local-vm-provisioner-nix
docker volume rm local-vm-provisioner-nix-2.35.6
```

## Add an image

For example, to use a newer release. Never edit an entry in use: add a new one with its own
name, such as `ubuntu24-jan`.

**1. Find the image and its official checksum.** These commands show the checksums of the
images in the example file:

```bash
curl -s https://cloud-images.ubuntu.com/releases/noble/release-20261213/SHA256SUMS | grep server-cloudimg-amd64.img
curl -s https://cloud-images.ubuntu.com/releases/resolute/release-20261212/SHA256SUMS | grep server-cloudimg-amd64.img
curl -s https://cloud.debian.org/images/cloud/trixie/20261209-2687/SHA512SUMS | grep generic-amd64-20261209-2687.qcow2
curl -s https://dl.rockylinux.org/pub/rocky/9/images/x86_64/CHECKSUM | grep GenericCloud-Base-9.9
curl -s https://dl.rockylinux.org/pub/rocky/10/images/x86_64/CHECKSUM | grep GenericCloud-Base-10.3
curl -s https://cloud.centos.org/centos/9-stream/x86_64/images/CentOS-Stream-GenericCloud-9-20261215.0.x86_64.qcow2.SHA256SUM
curl -s https://cloud.centos.org/centos/10-stream/x86_64/images/CentOS-Stream-GenericCloud-10-20261215.0.x86_64.qcow2.SHA256SUM
```

**2. Add the entry** to `images` in `stacks/host/terraform.tfvars`, then preview:

```bash
make fmt
make validate STACK=host
make plan STACK=host
```

Expected: `Plan: 2 to add, 0 to change, 0 to destroy.` for each new image: a download and a
base image. **If anything is replaced or destroyed, don't apply.**

**3. Download it:**

```bash
make apply STACK=host
virsh vol-list vm-disks
```

Expected: `base-<image>.qcow2` is listed. New VMs can now use the image.

## Clean up an old DHCP lease (optional)

After a VM is deleted, its lease can stay listed until its expiry time. It does
no harm and disappears by itself, so you can simply wait.

To remove it right away, first check that the VM is gone or shut off, and look
up the lease:

```bash
virsh list --all
virsh net-dhcp-leases lab1
```

**Don't release the lease of a running VM:** its address could be given to
another VM.

Install the tool, once only:

```bash
sudo apt install dnsmasq-utils
```

Release the lease, using the values from the lease list. This **changes** the
DHCP server's list:

```bash
# sudo dhcp_release virbr-<network> <IP address> <MAC address> <Client ID>
sudo dhcp_release virbr-lab1 192.168.150.202 52:54:00:c6:b7:d5 01:52:54:00:c6:b7:d5
```

Write the IP address without `/24`. Check the result:

```bash
virsh net-dhcp-leases lab1
```

Expected: the lease is no longer listed. These steps haven't been tested on
this computer yet. If the lease is still there, wait until it expires.

Don't restart the network or edit libvirt's lease files to clear a lease: a
restart disconnects every running VM on that network.

## If something goes wrong

```bash
virsh list --all
virsh net-dhcp-leases lab1
virsh domstate ubuntu-01 --reason
virsh console ubuntu-01    # leave with Ctrl+]
sudo tail -n 50 /var/log/libvirt/qemu/ubuntu-01.log
sudo journalctl -k --since "15 min ago" | grep -i apparmor
```

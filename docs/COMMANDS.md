# Commands, step by step

Run everything from the project folder, in this order. If a step fails, stop
there and keep the output.

```bash
cd ~/DevOps/GIT/local-vm-provisioner
```

## Once only: set up your shell

The `make` commands don't need this: Terraform reads your settings from
`stacks/vms/local.auto.tfvars` by itself. This setup is for the `virsh` and
`ssh` commands, which don't read that file.

**1. Make `virsh` show the system VMs.** Add this line to `~/.bashrc`, then open
a new terminal:

```bash
export LIBVIRT_DEFAULT_URI=qemu:///system
```

**2. Set the login for `ssh`.** Add this to `~/.ssh/config`, with the username
from `stacks/vms/local.auto.tfvars` and the private key that matches its public
key (the same path without `.pub`):

```
Host 192.168.150.* 192.168.151.*
    User your-username
    IdentityFile ~/.ssh/id_ed25519
```

These are the addresses of `lab1` and `lab2`. If you add a network, add its
addresses to the `Host` line.

**3. Check**

```bash
virsh uri
ssh -G 192.168.150.200 | grep -E '^(user|identityfile) '
```

Expected: `qemu:///system`, then your username and private key.

All `virsh` commands here only read information, unless marked.

`make plan` only shows changes and saves them. `make apply` runs exactly that
saved plan **without asking again**, so read the plan first.

## Part 0: checks before you start

**Is virtualization working?**

```bash
virt-host-validate qemu
systemctl is-active libvirtd.socket
id -nG | grep -ow libvirt
virsh version
```

Expected: the `/dev/kvm` lines say `PASS`, then `active`, `libvirt` and QEMU
8.2.2. Two `WARN` lines, about the cgroup `devices` controller and Secure
Guest support, are normal on this computer.

**What exists now?**

```bash
virsh list --all
virsh net-list --all
virsh pool-list --all
```

Expected: no VMs, and only `default` as network and pool.

**Are your settings ready?** Create the files that don't exist yet (`-n` keeps
existing ones), then fill in your username and public key in `local.auto.tfvars`:

```bash
cp -n stacks/host/terraform.tfvars.example stacks/host/terraform.tfvars
cp -n stacks/vms/terraform.tfvars.example stacks/vms/terraform.tfvars
cp -n stacks/vms/local.auto.tfvars.example stacks/vms/local.auto.tfvars
cat stacks/vms/local.auto.tfvars
```

**Are the addresses, folder and SSH key ready?**

```bash
ip route | grep -E '192\.168\.15[01]\.' || echo "free"
ls -d /var/lib/libvirt/vm-disks
ls ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub    # use your own key's name
df -h /var/lib/libvirt
free -h
```

Expected: `free`, then `No such file or directory` (the folder isn't created
yet), both key files, and enough free disk and at least 2 GB available memory.

If `lab1`, `lab2`, `vm-disks` or `ubuntu-01` already exists, stop: something
else created it.

## Part 1: shared resources (`host`)

Creates the networks `lab1` and `lab2`, the pool `vm-disks` and five base
images: Ubuntu 24.04 and 26.04, Debian 13, Rocky Linux 9 and 10.

The numbers below are for a first installation. If you already applied `host`
with only Ubuntu 24.04, go to "Once only: update `host`" instead.

**1. Prepare Terraform**

```bash
make init STACK=host
make validate STACK=host
```

Expected: `Success! The configuration is valid.`

**2. Preview**

```bash
make plan STACK=host
```

Expected: `Plan: 13 to add, 0 to change, 0 to destroy.`

**3. Create** (downloads five images, several hundred MB each)

```bash
make apply STACK=host
```

Expected: `Apply complete! Resources: 13 added, 0 changed, 0 destroyed.`

**4. Check**

```bash
virsh net-list --all
virsh net-dumpxml lab1
virsh net-dumpxml lab2
ip -br addr show virbr-lab1
ip -br addr show virbr-lab2
ip -br addr show virbr0
```

Expected: both networks are `active` with autostart `yes`. The XML shows
`forward mode='nat'` and the DHCP range `.200` to `.250`. The interfaces have
`192.168.150.1` and `192.168.151.1`. They show `DOWN` until a VM uses them.

```bash
virsh pool-list --all
virsh pool-info vm-disks
virsh vol-list vm-disks
virsh vol-info base-ubuntu24.qcow2 --pool vm-disks
```

Expected: the pool is `running` with autostart `yes`, and `base-ubuntu24.qcow2`,
`base-ubuntu26.qcow2`, `base-debian13.qcow2`, `base-rocky9.qcow2` and
`base-rocky10.qcow2` are listed.

Now check that Terraform agrees:

```bash
make plan STACK=host
```

Expected: `No changes.`

### Once only: update `host` for static IPs and the new images

Only needed if you applied `host` when it had just Ubuntu 24.04. It adds
Ubuntu 26.04, Debian 13, Rocky Linux 9 and 10, and saves the start of each DHCP
range, which static IPs need.

```bash
make fmt
make validate STACK=host
make plan STACK=host
```

Expected: `Plan: 8 to add, 0 to change, 0 to destroy.` That is a download and a
base image for each of `ubuntu26`, `debian13`, `rocky9` and `rocky10`. If you
already added some of them, expect 2 for each missing image. The outputs also
change. **If `ubuntu24`, a network or the pool is listed as replaced or
destroyed, don't apply.**

```bash
make apply STACK=host
virsh vol-list vm-disks
```

Expected: `8 added`, and five files whose names start with `base-`.

To compare the checksums with the official ones:

```bash
curl -s https://cloud-images.ubuntu.com/releases/resolute/release-20261212/SHA256SUMS | grep server-cloudimg-amd64.img
curl -s https://cloud.debian.org/images/cloud/trixie/20261209-2687/SHA512SUMS | grep generic-amd64-20261209-2687.qcow2
curl -s https://dl.rockylinux.org/pub/rocky/9/images/x86_64/CHECKSUM | grep GenericCloud-Base-9.9
curl -s https://dl.rockylinux.org/pub/rocky/10/images/x86_64/CHECKSUM | grep GenericCloud-Base-10.3
```

## Part 2: first VM (`vms`)

Creates `ubuntu-01`. Part 1 must be finished first.

**5. Prepare Terraform**

```bash
make init STACK=vms
make validate STACK=vms
```

**6. Preview**

```bash
make plan STACK=vms
```

Expected: `Plan: 5 to add, 0 to change, 0 to destroy.`

**7. Create** (waits up to 5 minutes for the VM to get an IP address)

```bash
make apply STACK=vms
```

**Check the VM from your computer**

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
- the pool now holds the base image, the VM disk and the cloud-init ISO
- the VM disk is based on `base-ubuntu24.qcow2`

**8. Get the IP address and log in**

```bash
make output STACK=vms
ssh <IP>
```

**9. Check cloud-init, inside the VM**

```bash
cloud-init status --wait --long
hostname
df -h /
systemctl is-active qemu-guest-agent
exit
```

Expected: `status: done` with no errors, hostname `ubuntu-01`, a disk of about
20 GB, and `active`.

Back on your computer, ask the guest agent:

```bash
virsh domifaddr ubuntu-01 --source agent
virsh guestinfo ubuntu-01 --os
```

Expected: the VM's addresses and Ubuntu 24.04 as its operating system.

**10. Check that nothing is left to change**

```bash
make plan STACK=vms
```

Expected: `No changes.`

## Part 3: reboot test

This confirms that our workaround for a known provider bug works.

**11. Restart your computer**, then run:

```bash
cd ~/DevOps/GIT/local-vm-provisioner
virsh net-list --all
virsh pool-list --all
virsh list --all
```

Expected: `lab1`, `lab2` and `vm-disks` started by themselves, and `ubuntu-01`
is `shut off`.

```bash
make plan STACK=host
make plan STACK=vms
```

Expected: `host` shows `No changes.` For `vms`, the only expected changes are
that `ubuntu-01` is started again (`running`) and its IP address in the outputs,
because VMs don't start with the computer by default. Nothing should be
created, replaced or destroyed.

**12. Start the VM again**

```bash
make apply STACK=vms
```

## Test the other operating systems

Create one VM at a time, so a problem is easy to place. Add one of these lines
to `stacks/vms/terraform.tfvars`:

```hcl
ubuntu26-01 = { image = "ubuntu26" }
debian-01   = { image = "debian13" }
rocky9-01   = { image = "rocky9" }
rocky10-01  = { image = "rocky10" }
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

Expected: the right operating system, `status: done` with no errors, `active`,
and the VM's address.

## NixOS

Build the base image once, then create NixOS VMs like any other. Part 1 must be
finished first.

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

**Build a newer image later.** Use a new name, because an image in use can't be
replaced:

```bash
make image-lock
make image NAME=nixos2611-jan
```

**Free the space used by Nix.** It is downloaded again for the next build:

```bash
docker volume ls --filter name=local-vm-provisioner-nix
docker volume rm local-vm-provisioner-nix-2.35.6
```

## Everyday use

| Task | Edit | Then run |
|---|---|---|
| Add, change or remove a VM | `stacks/vms/terraform.tfvars` | `make plan STACK=vms`, read it, `make apply STACK=vms` |
| Add a network, pool or image | `stacks/host/terraform.tfvars` | `make plan STACK=host`, read it, `make apply STACK=host` |
| Show IP addresses | | `make output STACK=vms` |

**Stop if a plan says `must be replaced` or `destroy` and you didn't expect it.**
For a VM, it means its OS disk will be erased.

## Delete one VM

Example: `ubuntu-02`. **This erases its disk.**

1. In `stacks/vms/terraform.tfvars`, delete the `ubuntu-02` line or put `#` in
   front of it.
2. Preview:

   ```bash
   make plan STACK=vms
   ```

   Expected: `Plan: 0 to add, 0 to change, 5 to destroy.` Every item must start
   with `module.vm["ubuntu-02"]`. If another VM is listed, don't apply.

3. Delete it and check:

   ```bash
   make apply STACK=vms
   virsh list --all
   virsh vol-list vm-disks
   ```

   Expected: `ubuntu-02` and its two files are gone. The other VMs are unchanged.

To only switch a VM off and keep its disk, set `running = false` on its line
instead, then plan and apply.

Don't delete VMs with `virsh undefine` or virt-manager: Terraform would create
them again on the next apply.

## Delete all VMs

```bash
make destroy STACK=vms
```

Terraform lists what it will delete and asks you to type `yes`. The networks,
pool and base image stay. Check the result:

```bash
virsh list --all
virsh vol-list vm-disks
```

Expected: no VMs from the settings file, and only `base-` files in the pool.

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

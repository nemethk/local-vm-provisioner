# Local VM Provisioner

Creates and manages local QEMU/KVM virtual machines with Terraform, cloud
images and cloud-init. Supports Ubuntu, Debian, Rocky Linux and NixOS.

| Directory | Purpose |
|---|---|
| `stacks/host` | Shared networks, storage pools and base images |
| `stacks/vms` | Your virtual machines |
| `modules/vm` | Logic for one VM: OS disk, cloud-init ISO, domain |
| `nix` | NixOS base image, and the base module for NixOS VMs |
| [`docs/COMMANDS.md`](docs/COMMANDS.md) | Commands step by step, with checks and expected results |

For normal use you only edit the two `terraform.tfvars` files. Your username and
SSH key are in `stacks/vms/local.auto.tfvars`. These three files are not in Git;
each has an `.example` file next to it that is.

## First use

You need Terraform 1.17, libvirt, curl, make and membership of the `libvirt` group.
To install QEMU/KVM and libvirt, follow [`PREREQUISITES.md`](PREREQUISITES.md).

Create your settings files, then set your username and public key in
`local.auto.tfvars`:

```bash
cp -n stacks/host/terraform.tfvars.example stacks/host/terraform.tfvars
cp -n stacks/vms/terraform.tfvars.example stacks/vms/terraform.tfvars
cp -n stacks/vms/local.auto.tfvars.example stacks/vms/local.auto.tfvars
```

Create the shared resources and the VMs:

```bash
make init  STACK=host
make plan  STACK=host      # review
make apply STACK=host      # applies exactly the plan you reviewed

make init  STACK=vms
make plan  STACK=vms
make apply STACK=vms
make output STACK=vms      # IP address and ssh command
```

`apply` returns once the VM has an IP address. Cloud-init is still installing
packages at that point. To wait for it, log in and run `cloud-init status --wait`
(not on NixOS, which has nothing to install).

Always use `make` rather than calling Terraform directly. It keeps file
permissions private and sets `TMPDIR`, so the cloud-init ISOs survive a reboot
(the provider would otherwise put them in `/tmp`, which is cleared at boot).

## Managing VMs

Edit `stacks/vms/terraform.tfvars`, then plan and apply:

```hcl
vms = {
  ubuntu-01 = { image = "ubuntu24" }
  ubuntu-02 = { image = "ubuntu24", cpu = 4, memory_gb = 4, disk_gb = 40 }
}
```

| Change | Effect |
|---|---|
| Add or remove an entry | Creates or deletes that VM only |
| `cpu`, `memory_gb`, `network` | Restarts the VM, keeps its disk |
| `running` | Starts or stops the VM |
| `disk_gb`, `image`, `ip`, `pool`, `packages`, user or SSH key | **Rebuilds the VM and erases its OS disk** |
| Renaming an entry | **Deletes the VM and creates a new one** |

Cloud-init applies most settings only on first boot, which is why changing them
means a rebuild. The plan shows rebuilds as `must be replaced`. Editing
`modules/vm/templates/` affects every VM.

`make destroy STACK=vms` deletes **all** VMs.

## IP addresses: DHCP or static

Each VM gets its address in one of two ways. The `ip` setting decides which:

```hcl
vms = {
  ubuntu-01 = { image = "ubuntu24" }                        # DHCP
  ubuntu-02 = { image = "ubuntu24", ip = "192.168.150.10" } # static
}
```

| | DHCP (default) | Static |
|---|---|---|
| How to choose it | Leave out `ip` | Set `ip` |
| Address | Assigned by the network | The one you chose |
| Can it change? | Yes, although it usually stays the same | No |
| Good for | Test and short-lived VMs | Servers, cluster nodes, anything other machines connect to |
| `make apply` | Waits until the VM has an address | Doesn't wait: allow a minute before using SSH |
| Find the address | `make output STACK=vms` | You already know it |

DHCP and static VMs can share a network. Their address ranges are separate, so
they can't collide:

| Network | Host (gateway, DNS) | Static | DHCP |
|---|---|---|---|
| `lab1` (default) | `192.168.150.1` | `192.168.150.2` – `.199` | `192.168.150.200` – `.250` |
| `lab2` | `192.168.151.1` | `192.168.151.2` – `.199` | `192.168.151.200` – `.250` |

For a static address on `lab2`, set both values:

```hcl
ubuntu-03 = { image = "ubuntu24", network = "lab2", ip = "192.168.151.10" }
```

- **The plan checks static addresses.** It rejects one that is outside the
  network's static range or used twice in the file.
- **Choose before you create the VM.** Adding, changing or removing `ip` later
  rebuilds the VM and erases its OS disk.
- **VMs created by hand** on these networks should use DHCP, so they never take
  a static address.
- **The ranges** are set by `cidr`, `dhcp_start` and `dhcp_end` in
  `stacks/host/terraform.tfvars`. Changing them on an existing network replaces
  the network and disconnects its VMs.

## Managing networks, pools and images

Edit `stacks/host/terraform.tfvars`.

- **Networks:** changing an existing network replaces it and disconnects its VMs.
- **Available images:** `ubuntu24`, `ubuntu26`, `debian13`, `rocky9` and `rocky10`.
  `nixos2611` has to be built first: see [NixOS](#nixos).
- **Images:** never edit an entry in use. Add a new one, such as `ubuntu24-jan`,
  and point VMs at it.
- **Pools and images can't be deleted by accident.** To remove one on purpose,
  make sure no VM uses it, remove `prevent_destroy` in `stacks/host/main.tf`,
  apply, then put it back. `make destroy STACK=host` is blocked the same way.

## NixOS

There is no official NixOS cloud image, so this project builds its own. Nix runs
in a Docker container and isn't installed on your computer. The steps are in
[`docs/COMMANDS.md`](docs/COMMANDS.md#nixos).

NixOS VMs use the same settings as the others, including `ip`, except that
`packages` can't be used.

| | Set by |
|---|---|
| Hostname, user, SSH key | Cloud-init, on first boot |
| Static IP address | `ip` in `terraform.tfvars`, applied at every boot by `nix/base.nix` |
| SSH, passwordless sudo, guest agent, DHCP, curl, git | The image (`nix/base.nix`) |
| Everything else | `nixos-rebuild`, from a separate configuration repository |

That repository must import `nixosModules.base` from this project's flake in the
configuration of every VM. Without it, `nixos-rebuild` can leave a VM unable to
boot or unreachable. Each VM must also set its own `networking.hostName` and
`system.stateVersion` (the release it was created with, such as `"26.11"`).

Terraform doesn't see changes made by `nixos-rebuild`. If Terraform rebuilds the
VM, it starts again from the base image. A new image is only for new VMs:
existing ones are updated with `nixos-rebuild`.

## State and secrets

State is in `state/`, one file per stack. It is plain text and not in Git, and
neither are your `.tfvars` files, so include them all in your backups.
`git clean -fdx` deletes them. Cloud-init content is
stored in state, so never put passwords or tokens in it.

## Troubleshooting

```bash
export LIBVIRT_DEFAULT_URI=qemu:///system
virsh list --all
virsh net-dhcp-leases lab1
virsh console ubuntu-01            # boot messages; leave with Ctrl+]
ssh <user>@<ip> cloud-init status --long
```

The VM has no password, so the console shows boot output but does not allow login.
After a rebuild, SSH warns about a changed host key. Clear it with `ssh-keygen -R <ip>`.

## License

[MIT](LICENSE)

# Local VM Provisioner

Creates and manages base virtual machines on your own computer, with Terraform, QEMU/KVM,
cloud images and cloud-init.

Every VM comes with a hostname, a DHCP or static address, your user with your SSH key and
passwordless `sudo`, the QEMU guest agent, `curl` and `git`. Anything else you install
yourself, or with a separate project.

## Supported systems

| System | Image name |
|---|---|
| Ubuntu 24.04 | `ubuntu24` |
| Ubuntu 26.04 | `ubuntu26` |
| Debian 13 | `debian13` |
| Rocky Linux 9 and 10 | `rocky9`, `rocky10` |
| CentOS Stream 9 and 10 | `centos9`, `centos10` |
| NixOS 26.11 | `nixos2611`, which you [build first](#nixos) |

## First use

First prepare your computer with [PREREQUISITES.md](PREREQUISITES.md). It covers QEMU/KVM,
libvirt, Terraform and the other tools you need.

**1. Create your settings files.** Git ignores the copies:

```bash
cp -n stacks/host/terraform.tfvars.example stacks/host/terraform.tfvars
cp -n stacks/vms/terraform.tfvars.example stacks/vms/terraform.tfvars
cp -n stacks/vms/local.auto.tfvars.example stacks/vms/local.auto.tfvars
```

| File | What you set there |
|---|---|
| `stacks/vms/local.auto.tfvars` | Your username and public SSH key. **Edit this one first** |
| `stacks/vms/terraform.tfvars` | Your VMs. It starts with one, `ubuntu-01` |
| `stacks/host/terraform.tfvars` | Networks, storage pools and images. Remove the images you don't need: together they are about 5 GB |

**2. Create the networks, the storage pool and the images:**

```bash
make init  STACK=host
make plan  STACK=host      # review
make apply STACK=host      # applies exactly the plan you reviewed
```

**3. Create the VMs:**

```bash
make init   STACK=vms
make plan   STACK=vms
make apply  STACK=vms
make output STACK=vms      # IP address and ssh command
```

Cloud-init may still be installing packages when `apply` returns. To wait for it, log in and
run `cloud-init status --wait` (not on NixOS, which has nothing to install).

**Always use `make`** rather than calling Terraform directly. It keeps file permissions
private and sets `TMPDIR`, so the cloud-init ISOs survive a reboot. The provider would
otherwise put them in `/tmp`, which is cleared at boot.

For the same steps with checks and expected results, see
[docs/COMMANDS.md](docs/COMMANDS.md).

## Manage VMs

Edit `stacks/vms/terraform.tfvars`, then run `make plan STACK=vms` and
`make apply STACK=vms`:

```hcl
vms = {
  ubuntu-01 = { image = "ubuntu24" }
  debian-01 = { image = "debian13", cpu = 4, memory_gb = 4, disk_gb = 40 }
}
```

| Change | Effect |
|---|---|
| Add an entry | Creates that VM only |
| `running` | Starts or stops the VM |
| `cpu`, `memory_gb`, `network` | Restarts the VM, keeps its disk |
| `disk_gb`, `image`, `ip`, `pool`, `packages` | **Rebuilds the VM and erases its OS disk** |
| Username or SSH key | **Rebuilds all VMs and erases their OS disks** |
| Rename an entry | **Deletes the VM and creates a new one** |
| Remove an entry | **Deletes that VM and its disk** |

- **Read the plan before you apply it.** It shows a rebuild as `must be replaced`.
- **Why a rebuild?** Cloud-init applies most settings only on first boot. For the same
  reason, editing `modules/vm/templates/` rebuilds every VM that uses the template.
- **Moving a VM with a static `ip`** to another network also needs a new `ip`, so it is
  rebuilt.
- **`make destroy STACK=vms` deletes all VMs.**

## DHCP or static address

Without `ip`, a VM gets its address by DHCP. With `ip`, it keeps the one you choose:

```hcl
vms = {
  ubuntu-01 = { image = "ubuntu24" }                                            # DHCP
  ubuntu-02 = { image = "ubuntu24", ip = "192.168.150.10" }                     # static, lab1
  ubuntu-03 = { image = "ubuntu24", ip = "192.168.151.10", network = "lab2" }   # static, lab2
}
```

| | DHCP (default) | Static |
|---|---|---|
| Good for | Test and short-lived VMs | Servers, cluster nodes, anything other machines connect to |
| Can it change? | Yes, although it usually stays the same | No |
| `make apply` | Waits until the VM has an address | Doesn't wait: allow a minute before using SSH |
| Find the address | `make output STACK=vms` | You already know it |

Both can share a network, because their ranges are separate:

| Network | Host (gateway, DNS) | Static | DHCP |
|---|---|---|---|
| `lab1` (default) | `192.168.150.1` | `192.168.150.2` – `.199` | `192.168.150.200` – `.250` |
| `lab2` | `192.168.151.1` | `192.168.151.2` – `.199` | `192.168.151.200` – `.250` |

- **Choose before you create the VM.** Adding, changing or removing `ip` later rebuilds it.
- **The plan checks static addresses.** It rejects one that is outside the network's static
  range or used twice in the file.
- **VMs created by hand** on these networks should use DHCP, so they never take a static
  address.

## Manage networks, pools and images

Edit `stacks/host/terraform.tfvars`, then run `make plan STACK=host` and
`make apply STACK=host`. Adding a new entry doesn't change existing VMs.

- **Networks:** changing one, including its address ranges, replaces it and **disconnects
  its VMs**.
- **Images:** never edit an entry in use. Add a new one, such as `ubuntu24-jan`, and use it
  for new VMs.
- **Pools and images can't be deleted by accident.** To remove one on purpose, make sure no
  VM uses it, remove `prevent_destroy` in `stacks/host/main.tf`, apply, then put it back.
  `make destroy STACK=host` is blocked the same way.

## NixOS

There is no official NixOS cloud image, so this project builds its own, in a Docker
container: Nix isn't installed on your computer. Follow the steps in
[docs/COMMANDS.md](docs/COMMANDS.md#nixos).

NixOS VMs use the same settings as the others, except that `packages` can't be used.

| | Set by |
|---|---|
| Hostname, user, SSH key | Cloud-init, on first boot |
| Static IP address | `ip` in `terraform.tfvars`, applied at every boot by `nix/base.nix` |
| SSH, passwordless `sudo`, guest agent, DHCP, `curl`, `git` | The image (`nix/base.nix`) |
| Everything else | `nixos-rebuild`, from a separate configuration repository |

In that separate repository, every VM must:

- import `nixosModules.base` from this project's flake. Without it, `nixos-rebuild` can leave
  the VM unable to boot or unreachable.
- set its own `networking.hostName`, and `system.stateVersion` to the release it was created
  with, such as `"26.11"`.

Terraform doesn't see changes made by `nixos-rebuild`. If it rebuilds the VM, the VM starts
again from the base image. A new image is only for new VMs: update existing ones with
`nixos-rebuild`.

## State, secrets and backups

- **Back up `state/` and your `.tfvars` files.** They aren't in Git, and `git clean -fdx`
  deletes them. Without its state, Terraform no longer knows which VMs it manages.
- **Never put passwords or tokens in the settings.** The state stores them, and everything
  for cloud-init, as plain text.

## Troubleshooting

These commands help to find a problem:

```bash
export LIBVIRT_DEFAULT_URI=qemu:///system
virsh list --all
virsh net-dhcp-leases lab1
virsh console ubuntu-01            # boot messages; leave with Ctrl+]
ssh <user>@<ip> cloud-init status --long
```

| Problem | Explanation |
|---|---|
| The console doesn't let you log in | Normal: the VM has no password. Use SSH |
| SSH warns about a changed host key | Expected after a rebuild. Run `ssh-keygen -R <ip>` |
| `Provider produced inconsistent result after apply`, with `.id: was null` | A provider bug that can appear when you start a stopped VM. The VM does start. Run `make plan STACK=vms`: if it says `No changes`, all is well |

## Project layout

| Path | Contents |
|---|---|
| `stacks/host` | Shared networks, storage pools and base images |
| `stacks/vms` | Your virtual machines |
| `modules/vm` | Logic for one VM: OS disk, cloud-init ISO, virtual hardware |
| `nix` | NixOS base image, and the base module for NixOS VMs |
| [PREREQUISITES.md](PREREQUISITES.md) | How to prepare your computer |
| [docs/COMMANDS.md](docs/COMMANDS.md) | Commands step by step, with checks and expected results |

## License

[MIT](LICENSE)

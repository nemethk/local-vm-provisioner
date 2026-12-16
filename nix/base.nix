# What a NixOS VM needs to run on this project's virtual hardware and to be
# reachable over SSH. It must match modules/vm: BIOS boot, OS disk on /dev/vda,
# one network card, cloud-init ISO in the CD drive.
{
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [
    # Disk layout, GRUB, and growing the root partition to the disk's size.
    "${modulesPath}/virtualisation/disk-image.nix"
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  image.format = "qcow2";
  image.efiSupport = false;

  # Show the boot menu and boot messages on the text console (virsh console).
  boot.kernelParams = [ "console=ttyS0,115200" ];
  boot.loader.grub.extraConfig = ''
    serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1
    terminal_input console serial
    terminal_output console serial
  '';

  # Empty, so that cloud-init can set the name. A VM's own configuration should
  # set networking.hostName.
  networking.hostName = lib.mkDefault "";

  # DHCP on the only network card, unless the VM has a static address. The interface name depends on the virtual
  # hardware. Using the MAC as identifier keeps the same lease after a rebuild.
  networking.useNetworkd = true;
  networking.useDHCP = false;
  systemd.network.networks."10-lan" = {
    matchConfig.Name = "en*";
    networkConfig.DHCP = lib.mkDefault "ipv4";
    dhcpV4Config.ClientIdentifier = "mac";
  };

  # Static address: read it from network-config on the cloud-init ISO, which is
  # written by modules/vm. This runs at every boot and is part of this module, so
  # the address survives both reboots and nixos-rebuild. Without a static
  # address it does nothing, and the DHCP settings above apply.
  # Cloud-init can't do this here: it would match the card by a wrong name.
  systemd.services.static-address = {
    description = "Apply the static IP address from the cloud-init ISO";
    wantedBy = [ "multi-user.target" ];
    wants = [ "dev-sr0.device" ];
    after = [ "dev-sr0.device" ];
    before = [ "systemd-networkd.service" ];
    unitConfig.ConditionPathExists = "/dev/sr0";
    path = [
      pkgs.util-linux
      pkgs.yq-go
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # The ISO is mounted for this service only, and unmounted when it ends.
      PrivateMounts = true;
      RuntimeDirectory = "static-address";
    };
    script = ''
      mount -o ro /dev/sr0 "$RUNTIME_DIRECTORY"
      config="$RUNTIME_DIRECTORY/network-config"

      address=$(yq '.ethernets.primary.addresses[0] // ""' "$config")
      if [ -z "$address" ]; then
        echo "No static address: using DHCP."
        exit 0
      fi
      mac=$(yq '.ethernets.primary.match.macaddress' "$config")
      gateway=$(yq '.ethernets.primary.routes[0].via' "$config")
      dns=$(yq '.ethernets.primary.nameservers.addresses[0]' "$config")

      # The first matching file wins, so "05-" takes precedence over "10-lan".
      mkdir -p /run/systemd/network
      printf '%s\n' \
        "[Match]" "MACAddress=$mac" \
        "[Network]" "Address=$address" "Gateway=$gateway" "DNS=$dns" \
        > /run/systemd/network/05-static.network
      echo "Static address: $address"
    '';
  };

  # Cloud-init sets the hostname, login user and SSH key on first boot.
  services.cloud-init = {
    enable = true;
    settings = {
      datasource_list = [
        "NoCloud"
        "None"
      ];
      # NixOS does these itself.
      network.config = "disabled";
      growpart.mode = "off";
      resize_rootfs = false;
      ssh_deletekeys = false;
      ssh_genkeytypes = [ ];
    };
  };

  # Cloud-init looks for its ISO only once, so wait until the CD drive is there.
  systemd.services.cloud-init-local = {
    wants = [ "dev-sr0.device" ];
    after = [ "dev-sr0.device" ];
  };

  # Keep the user that cloud-init created when nixos-rebuild runs.
  users.mutableUsers = true;
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    # Cloud-init writes the key to ~/.ssh/authorized_keys.
    authorizedKeysInHomedir = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  services.qemuGuest.enable = true;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # Lets nixos-rebuild copy a system built elsewhere to this VM. These users
    # already have passwordless sudo, so this gives them nothing extra.
    trusted-users = [ "@wheel" ];
  };

  environment.systemPackages = [
    pkgs.curl
    pkgs.git
  ];
}

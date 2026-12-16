{
  description = "NixOS base image and base module for local-vm-provisioner";

  # The exact revision is pinned in flake.lock. Update it with: make image-lock
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    {
      # Import this in the configuration of every NixOS VM created from the
      # image. It holds what the VM needs to boot and stay reachable.
      nixosModules.base = ./base.nix;

      nixosConfigurations.image = nixpkgs.lib.nixosSystem {
        modules = [
          self.nixosModules.base
          ./image.nix
        ];
      };

      packages.x86_64-linux.image = self.nixosConfigurations.image.config.system.build.image;
    };
}

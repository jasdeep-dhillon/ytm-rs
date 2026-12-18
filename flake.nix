{
  description = "Aeri, a native YouTube Music client";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    crane.url = "github:ipetkov/crane";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      crane,
      fenix,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems = fn: nixpkgs.lib.genAttrs supportedSystems (system: fn system);
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ fenix.overlays.default ];
          };
          rustToolchain = pkgs.fenix.latest.toolchain;
          craneLib = (crane.mkLib pkgs).overrideToolchain (_: rustToolchain);
        in
        {
          ytm-rs = pkgs.callPackage ./linux/package.nix { inherit craneLib; };
          default = self.packages.${system}.ytm-rs;
        }
      );
      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.default}/bin/ytm-rs";
        };
      });
      devShells = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system rustPlatform;
            overlays = [ fenix.overlays.default ];
          };
          toolchain = pkgs.fenix.minimal.toolchain;
          rustPlatform = pkgs.makeRustPlatform {
            cargo = toolchain;
            rustc = toolchain;
          };
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              stdenv
              rustc
              rust-analyzer
              cargo
              cargo-auditable
              clippy
              pkg-config
              wrapGAppsHook3

              webkitgtk_4_1
              gtk3
              cairo
              gdk-pixbuf
              libsoup_3
              glib
              openssl
              dbus
              alsa-lib
            ];
            # The shell's OpenSSL, not the copy other Linux builds compile in (Cargo.toml).
            OPENSSL_NO_VENDOR = "1";
            LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath (
              with pkgs;
              [
                wayland
                libxkbcommon
                vulkan-loader
                libGL
                libx11
                libxcursor
                libxrandr
              ]
            );
          };
        }
      );
    };
}

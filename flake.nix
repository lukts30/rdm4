{
  description = "A development shell for rdm4 project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    git-hooks-nix = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-parts,
      treefmt-nix,
      git-hooks-nix,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        treefmt-nix.flakeModule
        git-hooks-nix.flakeModule
      ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      perSystem =
        {
          pkgs,
          system,
          config,
          ...
        }:
        let
          cargoToml = builtins.fromTOML (builtins.readFile ./Cargo.toml);
        in
        {
          treefmt = {
            projectRootFile = "flake.nix";
            programs.rustfmt = {
              enable = true;
              edition = "2021";
            };
            programs.nixfmt.enable = true;
            programs.yamlfmt.enable = true;
            programs.actionlint.enable = true;
            programs.mdformat = {
              enable = true;
              plugins = p: [
                p.mdformat-gfm
              ];
            };
          };

          pre-commit = {
            check.enable = true;
            settings = {
              settings.rust.check.cargoDeps = pkgs.rustPlatform.importCargoLock {
                lockFile = ./Cargo.lock;
              };
              hooks.treefmt = {
                enable = true;
                package = config.treefmt.build.wrapper;
              };
              hooks.clippy = {
                enable = true;
                settings = {
                  allFeatures = true;
                  offline = false;
                };
              };
            };
          };

          packages = {
            gltf_validator = import ./nix/gltf-validator.nix { inherit pkgs; };

            rdm4-bin = pkgs.rustPlatform.buildRustPackage {
              pname = cargoToml.package.name;
              version = cargoToml.package.version;
              src = ./.;
              cargoLock.lockFile = ./Cargo.lock;
            };
            default = config.packages.rdm4-bin;
          }
          // pkgs.lib.optionalAttrs (system == "x86_64-linux") {
            # The Ubuntu test runner has no Nix store. Keep the Dart snapshot
            # at its original offset and EOF when changing the ELF interpreter.
            gltf_validator-linux =
              pkgs.runCommand "gltf_validator-linux"
                {
                  nativeBuildInputs = [
                    pkgs.python3
                    pkgs.patchelf
                  ];
                }
                ''
                  install -Dm755 ${config.packages.gltf_validator}/bin/gltf_validator "$out/bin/gltf_validator"
                  cd "$out/bin"
                  python3 - "$(patchelf --print-interpreter gltf_validator)" <<'PY'
                  from pathlib import Path
                  import sys

                  exe = Path("gltf_validator")
                  data = exe.read_bytes()
                  old = sys.argv[1].encode() + b"\0"
                  new = b"/lib64/ld-linux-x86-64.so.2\0"
                  assert len(new) <= len(old) and data.count(old) == 1
                  exe.write_bytes(data.replace(old, new.ljust(len(old), b"\0")))
                  PY
                '';
            gltf_validator-windows = import ./nix/gltf-validator.nix {
              inherit pkgs;
              windows = true;
            };
          };

          devShells.default = pkgs.mkShell {
            name = "rdm4-dev";
            RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";
            inputsFrom = [ config.pre-commit.devShell ];
            packages = with pkgs; [
              config.treefmt.build.wrapper
              cargo
              rustc
              rust-analyzer
              clippy
              rustfmt
              config.packages.gltf_validator
            ];
            shellHook = ''
              ${config.pre-commit.installationScript}
            '';
          };
        };
    };
}

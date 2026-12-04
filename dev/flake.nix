{
  description = "Development environment for nix-bun";

  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";

    # Keep repo-hooks on its own nixpkgs: its hk then matches the build on
    # ryoppippi.cachix.org instead of compiling locally.
    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.repo-hooks.flakeModules.default
      ];

      systems = import ../systems.nix;

      perSystem =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          bun = import ./.. { inherit pkgs; };
          treefmt = lib.getExe config.treefmt.build.wrapper;
        in
        {
          treefmt = {
            projectRoot = ./..;
            projectRootFile = "systems.nix";
            programs = {
              nixfmt.enable = true;
              deadnix.enable = true;
              statix.enable = true;
              typos.enable = true;
              oxfmt.enable = true;
            };
          };

          repo-hooks = {
            src = ./..;
            settings.hooks.pre-commit = {
              fix = true;
              stash = "git";
              steps = {
                treefmt = {
                  glob = "**/*";
                  check = "${treefmt} --fail-on-change --no-cache {{files}}";
                  fix = "${treefmt} {{files}}";
                };
                renovate-config-validator = {
                  glob = [
                    "**/renovate.json"
                    "**/renovate.json5"
                  ];
                  depends = [ "treefmt" ];
                  check = "${pkgs.renovate}/bin/renovate-config-validator {{files}}";
                };
                gitleaks = {
                  depends = [ "treefmt" ];
                  check = "${lib.getExe pkgs.gitleaks} git --pre-commit --redact --staged --verbose";
                };
              };
            };
          };

          packages = {
            inherit (pkgs) typos typos-lsp;
            inherit bun;
          };

          devShells.default = pkgs.mkShellNoCC {
            inherit (config.repo-hooks) shellHook;
            packages = [
              config.repo-hooks.runner
              config.packages.bun
              config.packages.typos
              config.packages.typos-lsp
              pkgs.gitleaks
            ];
          };
        };
    };
}

{
  description = "gtfs_reader: read General Transit Feed Specification (GTFS) zip files";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          name = "gtfs_reader";

          packages = with pkgs; [
            ruby_4_0

            # Native extension build dependencies (psych, date, etc.)
            libyaml
            zlib
            pkg-config

            # Handy for building test fixtures and inspecting GTFS feeds
            zip
            unzip
          ];

          shellHook = ''
            # Keep every gem inside the project, isolated from the system.
            export GEM_HOME="$PWD/.gem"
            export BUNDLE_PATH="$PWD/.bundle/vendor"
            export BUNDLE_BIN="$PWD/.bundle/bin"
            export PATH="$BUNDLE_BIN:$GEM_HOME/bin:$PATH"

            if ! bundle check >/dev/null 2>&1; then
              echo "gtfs_reader: run 'bundle install' to install the gem dependencies."
            fi
          '';
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-rfc-style);
    };
}

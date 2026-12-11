{ config, inputs, ... }:
let
  outer = config;
in
{
  perSystem =
    { pkgs, ... }:
    let
      wrapper = outer.flake.wrappers.pi-next.wrap { inherit pkgs; };
      standalone = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          {
            home.username = "pi-next-test";
            home.homeDirectory = "/home/pi-next-test";
            home.stateVersion = "24.11";
            home.packages = [ wrapper ];
          }
        ];
      };
    in
    {
      # Build the complete wrapper and Home Manager package merge, then check
      # that the launcher runs. Extension behavior belongs to upstream tests;
      # warnings, command inventories and private module layouts are not APIs.
      checks.pi-next = pkgs.runCommand "pi-next-build" { } ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        ${standalone.config.home.path}/bin/pi-next --version
        touch "$out"
      '';
    };
}

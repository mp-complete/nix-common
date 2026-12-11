{
  inputs = {
    nix-common.url = "path:..";
    nixpkgs.follows = "nix-common/nixpkgs";
    flake-parts.follows = "nix-common/flake-parts";
    import-tree.follows = "nix-common/import-tree";
    consumer-data = {
      url = "path:./fixture-data";
      flake = false;
    };
  };
  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        config,
        mkHost,
        ...
      }:
      {
        imports = [ inputs.nix-common.flakeModules.default ];
        username = "consumer";
        git = {
          userName = "Independent Consumer";
          userEmail = "consumer@example.invalid";
          forgejoUrls = [ ];
        };
        home.stateVersion = "24.11";

        # Extend an existing shared bucket in the consumer, not the producer.
        flake.modules.nixos.base = { inputs, ... }: {
          environment.variables.CONSUMER_MARKER = builtins.readFile (inputs.consumer-data + "/marker");
        };
        flake.modules.homeManager.base = { inputs, ... }: {
          home.sessionVariables.CONSUMER_MARKER = builtins.readFile (inputs.consumer-data + "/marker");
        };
        flake.modules.homeManager.skills = { inputs, ... }: {
          skills.availableExtra = [ "consumer-skill" ];
          skills.extra = [ "consumer-skill" ];
          programs.agent-skills.sources.consumer.path = inputs.consumer-data + "/skills";
        };
        flake.wrappers.consumer-tmux = { lib, ... }: {
          imports = [ inputs.nix-common.wrapperModules.my-tmux ];
          binName = "consumer-tmux";
          prefix = lib.mkForce "C-b";
        };
        flake.modules.homeManager.consumer-tmux = { pkgs, ... }: {
          home.packages = [ (config.flake.wrappers.consumer-tmux.wrap { inherit pkgs; }) ];
        };
        # Own both the derived wrapper and its installation bucket downstream.
        flake.wrappers.consumer-pi = { lib, ... }: {
          imports = [ inputs.nix-common.wrapperModules.pi-next ];
          binName = "consumer-pi";
          skills = [ (inputs.consumer-data + "/skills") ];
          appendSystemPrompts = [ "Independent consumer instructions." ];
          mcpServers = lib.mkForce { };
        };
        flake.modules.homeManager.consumer-pi = { pkgs, ... }: {
          home.packages = [ (config.flake.wrappers.consumer-pi.wrap { inherit pkgs; }) ];
        };

        flake.nixosConfigurations.fixture = mkHost {
          buckets = [
            "base"
            "dev"
            "ai"
            "skills"
            "consumer-tmux"
            "consumer-pi"
          ];
          modules = [
            {
              boot.isContainer = true;
              # The shared base enables resolved; do not inherit host DNS.
              networking.useHostResolvConf = false;
              networking.hostName = "fixture";
              system.stateVersion = "24.11";
              programs.nh.flake = "/home/consumer/config";
              home-manager.users.consumer.my.ai.copilot-cli.enable = true;
            }
          ];
        };

        # Force real NixOS and Home Manager derivation evaluation, including
        # their own assertions, without snapshots of upstream option values.
        flake.consumerContract =
          let
            c = config.flake.nixosConfigurations.fixture.config;
          in
          {
            system = c.system.build.toplevel.drvPath;
            home = c.home-manager.users.consumer.home.activationPackage.drvPath;
          };

        perSystem =
          { pkgs, ... }@system:
          let
            skills =
              config.flake.nixosConfigurations.fixture.config.home-manager.users.consumer.programs.agent-skills;
          in
          {
            # Build representative customized wrappers and the selected skill
            # bundle. Do not test upstream extension behavior or skill internals.
            checks.consumer = pkgs.runCommand "consumer-build" { } ''
              export HOME="$TMPDIR/home"
              mkdir -p "$HOME"
              ${system.config.packages.consumer-tmux}/bin/consumer-tmux -V
              ${system.config.packages.consumer-pi}/bin/consumer-pi --version
              ln -s ${skills.targetBundlePaths.agents} "$out"
            '';
          };
      }
    );
}

# nix-common

[![Check reusable flake](https://github.com/mp-complete/nix-common/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/mp-complete/nix-common/actions/workflows/check.yml)
[![Update flake lock](https://github.com/mp-complete/nix-common/actions/workflows/update-flake-lock.yml/badge.svg?branch=main)](https://github.com/mp-complete/nix-common/actions/workflows/update-flake-lock.yml)

An opinionated, reusable **dendritic flake-parts configuration library**: NixOS/Home Manager feature buckets, explicit package wrappers, editor/tool configurations, and extensible agent tooling.

Extracted from `mp-complete/nixdots` at `75a7ef92dc874c0812f08beaf4eb619bc164ecba`, with fresh history and the same upstream dependency pins. Personal machines and credentials live in a separate consumer; work configuration can live under a different owner without either repository depending on it.

## Consume

```nix
{
  inputs = {
    common.url = "github:mp-complete/nix-common";
    nixpkgs.follows = "common/nixpkgs";
    flake-parts.follows = "common/flake-parts";
    import-tree.follows = "common/import-tree";
  };
  outputs = inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.common.flakeModules.default
        (inputs.import-tree ./modules)
      ];
      username = "alice";
      git = {
        userName = "Alice Example";
        userEmail = "alice@example.com";
        forgejoUrls = [ ];
      };
      home.stateVersion = "24.11"; # use the existing machine's value
    };
}
```

Commit your own `flake.lock`. `common` is independently pinned by each consumer. Align Nixpkgs/Home Manager through `follows` rather than accidentally introducing multiple competing package sets. Pi deliberately retains its upstream-tested package set; do not blanket-rewrite every transitive Nixpkgs input.

A file such as `modules/hosts/laptop.nix` can use the shared builder:

```nix
{ mkHost, ... }: {
  flake.nixosConfigurations.laptop = mkHost {
    buckets = [ "base" "hardware" "dev" "ai" "skills" ];
    modules = [
      ./_hardware.nix
      {
        networking.hostName = "laptop";
        system.stateVersion = "24.11";
        programs.nh.flake = "/home/alice/src/config";
      }
    ];
  };
}
```

Importing a bucket opts into its feature. `mkHost` pulls both its NixOS and Home Manager contributions into the consumer's primary user. Hardware/desktop selection, real filesystem configuration, compatibility versions and activation remain consumer responsibilities. The library does not deploy any machine on import.

## Extend without forking

Each file under a consumer's `modules/` is a flake-parts module. It can merge any existing bucket:

```nix
{ config, inputs, lib, ... }: {
  flake.wrappers.consumer-tmux = {
    imports = [ inputs.common.wrapperModules.my-tmux ];
    binName = "consumer-tmux";
    prefix = lib.mkForce "C-b";
  };
  flake.modules.homeManager.consumer-tmux = { pkgs, ... }: {
    home.packages = [
      (config.flake.wrappers.consumer-tmux.wrap { inherit pkgs; })
    ];
  };
}
```

Wrappers remain explicit: `config.flake.wrappers.<name>.wrap { inherit pkgs; }`. There is no global wrapper overlay. The Pi registry is `pi.extensions`; wrapper extension lists and system prompt files can be extended using normal module merging.

**`pi-next` is a wrapper utility only.** It carries pinned npm resources, the
official completion notifier, Exa MCP, and the upstream `mk-pi-extension` skill.
Common exposes identical `wrappers.pi-next` and `wrappers.pi-coding-agent`
utilities (and corresponding `wrapperModules`), but no Pi-next installation
bucket, standalone package, public overlay or global skill source.
Each consumer derives its own wrapper and explicitly installs it:

```nix
{ config, inputs, ... }: {
  flake.wrappers.pi-work = {
    imports = [ inputs.common.wrapperModules.pi-next ];
    binName = "pi-work";
  };
  flake.modules.homeManager.work-pi = { pkgs, ... }: {
    home.packages = [ (config.flake.wrappers.pi-work.wrap { inherit pkgs; }) ];
  };
}
```

Select the consumer's `"work-pi"` bucket, or use
`inputs.common.wrappers.pi-next.wrap { inherit pkgs; ... }` directly in a
consumer-owned package list. Renaming `binName` also changes its default XDG
profile directory. See [pi-next integration](docs/pi-next.md)
for migration, pins and validation, and [the extraction scope](docs/pi-next-extraction.md)
for ownership boundaries.

For private/local skills, extend the registry and supply the source downstream:

```nix
{
  flake.modules.homeManager.skills = {
    skills.availableExtra = [ "team-review" ];
    skills.extra = [ "team-review" ];
    programs.agent-skills.sources.team.path = ./_skills;
  };
}
```

`skills.builtinExtra` adds always-selected consumer skills. The bundled generic
skills are `context-reflect`, `html-report`, and `writing-skills`, alongside the
enabled upstream engineering/productivity collection and
[`unslop`](https://github.com/theclaymethod/unslop) for prose cleanup, rewriting,
and voice teaching/mimicry. Unslop is pinned as a flake input and installed with
its scripts, references, and presets at `~/.agents/skills/unslop`; its standalone
scanners require Python 3.8+, which the bucket supplies on `PATH`. This belongs
to the shared `skills` bucket, not the Pi-next wrapper. Upstream reports that its
writing-quality benchmark has
not yet met its safety bar, so review suggested edits rather than treating scanner
success as proof of a safe rewrite.

Microsoft-owned skills
(`ado-pr-markdown`, `browser-control`, `figma-to-spec`, and `fluent-ui-v9`) and the
corporate warehouse review skill are not shipped. Consumers provide their own
source and selection; nix-common does not import the private collection.

When migrating from older pins, supply these skills from the consumer source.
Any existing `skills.extra = [ "figma-to-spec" "fluent-ui-v9" ];` selection also
needs those names registered in `skills.availableExtra`, or can be replaced with
source-level `programs.agent-skills.skills.enableAll` in the consumer.
Browser-agent tooling, CDP startup, and browser skills are consumer-owned; common
does not register a browser-agent extension. The generic `playwright` dev-shell
aspect still supplies Linux libraries for project tests. `html-report` can use
an independently installed browser tool without assuming its implementation.

Common-owned dependency inputs are captured lexically by the pinned `import-tree.addScoped` facility. Shared **configuration** still evaluates inside the consumer's flake-parts graph, so downstream identities, bucket additions and wrapper changes are not frozen to producer defaults. Ordinary `inputs` in downstream NixOS/Home Manager modules refers to the consumer's inputs, including private ones.

## Secrets and service boundaries

Common contains **no encrypted credentials, recipient metadata, private endpoints, personal hosts, or private flake inputs**.

- `ai.secretSource = ./api-keys.enc.yaml` optionally binds consumer-owned SOPS YAML containing `github`. Default `null` permits normal interactive Copilot authentication without creating secret declarations or an `ai-env` template.
- Generic OpenClaw service buckets retain their process isolation/hardening. A node requires `services.openclaw-node.gatewayTokenFile`; a gateway requires flake-parts `openclaw.gatewayTokenFile`. These are runtime paths, never plaintext Nix strings. Consumers own provisioning, ownership/mode and restart behavior. Optional `openclaw.model` and `openclaw.publicUrl` have no personal defaults.
- Generic Atuin configuration remains shared; its encrypted sync key/binding is consumer-owned.
- WSL integration, including its GPG bootstrap/key delivery, remains downstream.
- Personal mounts, WireGuard declarations, SSH exposure and Forgejo runner provisioning remain consumer-owned.
- The complete graphical desktop stack is consumer-owned. `nix-personal` provides its desktop foundations, display managers, WMs, GUI wrappers, browsers, applications, wallpapers, desktop hardware, gaming, Wine, virtualization, QMK, and Proton Mail integration.
- Niri, Zen, and Noctalia—including their flake inputs, caches, modules, and host-specific configuration—are owned by `nix-personal`.
- `nix-common` intentionally retains no `desktop-*`, WM, browser, or personal graphical-application buckets; work consumers can remain CLI-focused WSL configurations.

Private repository visibility is not a Nix-store secrecy boundary. Never put credentials into derivations; choose builders/caches appropriate for private source.

## Standalone packages and validation

The producer uses the same reusable module with neutral example identity solely to expose packages/checks. Consume `flakeModules.default`, not producer-evaluated identity-bearing buckets.

```sh
nix build .#my-tmux --no-link
nix build .#television --no-link
nix build .#checks.x86_64-linux.pi-next --no-link
nix build .#nvim --no-link
bash tests/validate.sh --build
```

The validation script evaluates a **separate consumer flake** with a different identity, state version, extra input, custom skill source, and renamed wrappers. It forces NixOS and Home Manager derivation evaluation (including their built-in assertions), checks source boundaries, and runs the local scan-guard unit tests. With `--build`, it also builds the selected consumer skill bundle, runs tmux/Pi version commands, and builds the producer's Pi Home Manager package environment and daemon runners. It requires no work/personal credentials.

Checks are deliberately build-oriented for a single-user shared flake: no exact upstream tool/skill inventories, private extension imports, mocked upstream notification tests, or upstream skill file-layout assertions. Formatting remains available through `nix fmt`, but is not a CI or lock-update gate. Root `nix flake check` evaluates package outputs; it does **not** build every exported package or a full consumer system. Use targeted `nix build` commands for tools you change. See [the check audit](docs/flake-checks.md) for the full inventory and trade-offs.

The example's relative input is overridden explicitly in the test script for compatibility with Nix 2.26 Git-subdirectory resolution. See [example/README.md](example/README.md) before copying the fixture as a real repository.

## Compatibility and provenance

This extraction intentionally does not upgrade dependencies or fix unrelated host choices. Unknown bucket names retain the original class-filtering behavior; consumers should review their lists. Host-level desktop migrations, including Laplace's historical `sway` mismatch, are documented and handled by the personal consumer.

See [EXTRACTION-NOTES.md](EXTRACTION-NOTES.md) for boundaries. No new license is asserted for copied source or bundled third-party assets; retained notices continue to apply. Public visibility is not a blanket relicensing grant.

# Independent consumer fixture

This separate flake imports the public common module and exercises a small,
representative consumer configuration:

- A different username, Git identity and Home Manager state version.
- Consumer-owned inputs and additions to NixOS/Home Manager buckets.
- A consumer skill source and the shared skill selection.
- Copilot enabled without configured SOPS credentials.
- Renamed tmux and Pi wrappers, explicitly installed through consumer buckets.

`consumerContract` forces the NixOS system and Home Manager activation derivations
to evaluate, including their built-in assertions. It does not snapshot individual
option values or build the full system. `checks.x86_64-linux.consumer` builds the
custom wrappers and selected skill bundle and runs the two version commands.
Upstream extension behavior and skill file layouts are deliberately not tested.

Run from the common repository root with `bash tests/validate.sh --build` (omit
`--build` for evaluation and local checks only). Explicit local input overrides
avoid Nix 2.26's relative-path ambiguity for Git subdirectories. The fixture has
no separately committed lockfile; its common dependency's committed lock
preserves upstream versions. Do not run `nix flake check ./example` expecting the
same small build: the imported host-check module also exposes a full fixture
system build, which the validation script intentionally does not build.

For a real work/personal repository:

1. Use `github:mp-complete/nix-common` instead of `path:..`.
2. Remove the synthetic `consumer-data` input, `consumerContract`, fixture host and test-only wrappers/check.
3. Add your own `import-tree ./modules`, hardware/hosts, identity and any private inputs.
4. Generate and commit that repository's own `flake.lock`.

The fixture's stateVersion values are test data, not an instruction to upgrade a
real machine's compatibility version. See [the check audit](../docs/flake-checks.md)
for coverage and deliberate gaps.

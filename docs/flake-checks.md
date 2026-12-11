# Flake check audit

## Verdict

**Yes, this flake was over-testing upstream behavior for a single-user shared
configuration.** The problem was not the cost of the small local unit suite;
it was treating changing dependency details as contracts. Keep evaluation and
representative builds. Do not reproduce upstream extension test suites here.

The explicitly selected build targets drop from **9 to 3**: producer checks
from 6 to 2, and consumer checks from 3 to 1. This is target consolidation and
coverage removal, not a claim that build time or dependency downloads fall by
two-thirds. Most of the same runtime/package closure still builds.

## What failed before

`nix flake check --no-build --no-write-lock-file` passed, but
`bash tests/validate.sh --build` failed in `consumer-pi`. Running the producer
checks independently also failed in `pi-next` and `pi-next-skills`.

All three failures came from requiring empty stderr after starting Pi 1.8.0
without credentials/models. Pi emitted a normal “No models available” warning;
the test rejected it. The wrapper and dependencies built. This was a false
negative, not evidence that the wrapper could not build.

While replacing value snapshots with actual derivation evaluation, the consumer
fixture's NixOS assertion rejected inherited host DNS with `systemd-resolved`.
The container fixture now sets `networking.useHostResolvConf = false`. This fixes
the test fixture, not a consumer or production module.

## Complete gate inventory

| Previous gate | What it tested | Decision and current behavior |
| --- | --- | --- |
| CI formatting | Whole-tree output of the locked formatter | Removed as a CI/update gate. `nix fmt` stays available manually; formatter changes should not veto working builds. |
| Source boundary (`tests/check-boundary.py`) | No extracted host/work/secret paths, WSL/legacy wrapper/private skill artifacts, certain private environment markers or ciphertext | Kept unchanged. Cheap, local-only publication guard; not a comprehensive secret scanner. |
| Root flake evaluation | Output types, package derivations, app shape, check derivations | Kept. `nix flake check` validates standard outputs; custom output names can produce harmless warnings. |
| Consumer contract | Roughly thirty assertions about identity, exact skill lists/layout/source paths, package membership, wrapper API absences, Git settings and SOPS state | Replaced by evaluation of actual NixOS system and Home Manager activation derivations, including built-in module assertions. Fixture configuration still exercises consumer inputs, bucket extension, renamed wrappers, skills and credential-free Copilot. No value snapshots. |
| Local scan-guard unit suite | 13 tests of owned command-detection/tokenization logic | Kept. Small deterministic tests of our code, not upstream release details. |
| `pi-agent-eval` | Synthetic NixOS assertions, generated service/timer text, repository-backed and repository-free runner derivations | Kept unchanged. Builds runner scripts with their normal ShellCheck validation; uses a fake Pi executable and never starts a job. |
| `pi-next-api` | Alias equality and exact presence/absence of public packages/modules/overlay | Removed. Extraction-era API freeze, not a build test. |
| `pi-next-coexistence` | Build standalone Home Manager package environment | Folded into `pi-next`. Package merging/collision detection remains. It does not install a second legacy Pi package. |
| `pi-next` deep smoke | Exact skills/tools/commands/active tools, forbidden legacy names, Exa registration, config directories with spaces and overrides, subcommands, update rejection, assets, lazy UI imports, native zigpty/node-pty loads | Replaced by complete wrapper + Home Manager package-environment build and `pi-next --version`. No session starts, private extension imports, output snapshots or empty-stderr requirements. |
| `pi-next-skills` | Separate stripped-down wrapper session with exactly one expected skill | Removed. Duplicate runtime path and upstream resource-discovery contract. |
| `pi-next-notify` | Rewrite upstream TypeScript into a VM harness; exact event registration, OSC payloads, Windows PowerShell arguments | Removed. Tests an upstream example's implementation, not Nix packaging. |
| `consumer-wrapper` | Customized tmux build and version output text | Folded into `consumer`: build renamed tmux and require `-V` to exit successfully, without matching text. |
| `consumer-pi` | Customized Pi session, profile isolation, exact/inherited resource registration, selected prompt/MCP/skill behavior | Folded into `consumer`: build renamed Pi and require `--version` to exit successfully. No runtime resource assertions. |
| `consumer-skills` | Upstream unslop file tree and Python scanner output | Folded into `consumer`: build the actual selected skill bundle, without asserting upstream file names or executing upstream scripts. |
| Automatic per-host checks (`modules/flake/checks.nix`) | Full `system.build.toplevel` for each declared host | Unchanged. The producer declares no hosts. The example exposes a fixture-system check, but validation explicitly selects only its small `consumer` check; it does not build that system. Real downstream flakes retain their existing host-build behavior. |

### The 13 retained local unit tests

1. Block the motivating unbounded root scan.
2. Block Nix store scans.
3. Block mounted Windows-drive scans.
4. Block bare home-directory walks.
5. Do not treat piping to `head` as bounding a scan.
6. See through `sudo`, `env`/assignment prefixes as covered by the suite.
7. Recognize absolute scanner executable paths.
8. Find scans inside pipelines and command substitutions.
9. Allow explicit depth bounds.
10. Allow scans of specific subdirectories.
11. Ignore non-scanning commands mentioning broad paths.
12. Preserve quoted arguments when tokenizing.
13. Resolve command names through assignments and wrappers.

The scan-guard package also runs this suite during its own build. The direct
script invocation remains useful because the minimal Pi-next build does not
select the legacy scan-guard package. No new test framework was introduced.

## Current commands and CI policy

```sh
# Source boundary, consumer derivation evaluation, 13 local tests, flake evaluation
bash tests/validate.sh

# Same plus the consumer build and both root checks; used by both workflows
bash tests/validate.sh --build

# Producer checks only: Pi package environment/version and daemon runner builds
nix flake check --no-write-lock-file

# Optional formatting, not a merge gate
nix fmt
```

The build path uses `nix flake check`, rather than a duplicated list of root
check names, so future intentionally added checks cannot be silently omitted
from CI. The separate consumer uses explicit local input overrides and no
second committed lockfile. Neither path writes a lockfile.

Both push/PR validation and the nightly lock-update workflow use the same script.
The nightly schedule and validated-head merge behavior are unchanged. No input
pins or runtime/extension implementations were changed in this cleanup.

## Validation and deliberate gaps

Validated locally on x86_64-linux with Nix 2.34.9:

- `bash tests/validate.sh --build`: passed after simplification and fixture DNS fix.
- `bash tests/validate.sh`: passed.
- `nix flake check --no-write-lock-file`: passed as part of the full script.
- Formatting of the edited Nix files and `git diff --check`: passed.

Nix reused valid cached dependencies/derivations where available; this is not a
cold rebuild. GitHub-hosted CI itself was not run from this session.

The suite does **not** prove extension registration, native addon runtime loads,
UI/notification delivery, model/provider/MCP access, subagent execution, config
path edge cases or upstream skill script behavior. Those are intentional gaps;
check a specific integration manually when changing it or when it breaks.

Exported packages such as Neovim, Yazi, television and worktrunk are evaluated,
not all built by CI. The consumer's full system and activation closure are also
only evaluated. Build an affected package/real downstream host when changing
it; a full consumer system on every shared-input update would defeat this
minimal policy. Normal dependency derivation checks (hashes, compilation,
package-owned checks such as ShellCheck) remain in force.

**Recommendation:** stop here. Add a check only after a recurring, material
failure in locally owned integration code, and prefer a build or coarse success
condition over another inventory snapshot.

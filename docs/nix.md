# Nix flake

The single root `flake.nix` (flake-parts) declares implementation and component
catalogs, then uses a local `mkRecipe` factory to produce records containing
`library`, `runtime`, `test`, `repl`, and `check`. Thin projections expose those
records as packages, apps, checks, development shells, and overlay aliases.

This declarative settings → recipe record → output projection organization uses
[`tani/nix-common-lisp` at `c27b1d6`](https://github.com/tani/nix-common-lisp/tree/c27b1d60e50543b370ddf0aa7433c65dd72b06fb)
as an organizational reference only, not as a dependency. All implementations
come from the locked `nixos-unstable` nixpkgs input; a variant exists only when
the selected platform provides an available, unbroken implementation.

The flake targets x86-64 Linux, ARM64 Linux and Apple Silicon macOS.
The selected unstable Nixpkgs has dropped Intel macOS (`x86_64-darwin`), so
that platform is not advertised by this flake.

```sh
nix develop
nix develop .#sbcl
nix build .#lib-all-sbcl
nix run .#test-all-sbcl
nix run .#repl-prolog-sbcl
nix run .#prolog -- --help
nix run .#sat vendor/satch/test/true.cnf
```

`nix develop` selects the default shell, which contains every available
implementation plus Python, a C toolchain and SWI-Prolog. `nix develop
.#<implementation>` selects one implementation. Both set
`CL_SOURCE_REGISTRY` to the checkout.

The locked ABCL derivation already selects OpenJDK 17; it does not accept a
`jdk` override argument. MKCL's Nix Lisp wrapper loads the existing GNU11
bootstrap before compiling ASDF and retains it in packaged runtimes. This is
compiler configuration, without patching the host or external libraries.

## Components and implementations

Components and the systems they cover:

| Component | Library system | Test system |
|---|---|---|
| `advice` | `ooparts/advice` | `ooparts-tests/advice` |
| `prolog` | `ooparts/prolog` | `ooparts-tests/prolog` |
| `continuation` | `ooparts/continuation` | `ooparts-tests/continuation` |
| `sat` | `ooparts/sat` | `ooparts-tests/sat` |
| `regexp` | `ooparts/regexp` | `ooparts-tests/regexp` |
| `all` | `ooparts` | `ooparts-tests` |

Implementations are whatever nixpkgs provides and supports on the selected
platform: SBCL, ECL, ABCL, CCL, CLISP, Clasp, CMUCL and MKCL. Every component is
offered for every available implementation, so MKCL gets `continuation` and
`all` recipes as well; its continuation support depends on the internal adapters
in `src/continuation/environment.lisp` and `src/continuation/runtime.lisp`.

## Outputs

Packages, apps and checks follow a `<prefix>-<component>-<implementation>`
scheme:

- `packages.lib-<component>-<implementation>` — compiled library and test
  systems (plus the Prolog or SAT CLI module where applicable).
- `packages.test-<component>-<implementation>` — binary that loads the test
  system and runs its suite.
- `packages.repl-<component>-<implementation>` — binary that loads the library
  and starts a REPL.
- `packages.default` — the default recipe's library. The default recipe is
  `all-sbcl` when available, then `prolog-sbcl`, then any defined recipe.
- `apps.test-<component>-<implementation>` and
  `apps.repl-<component>-<implementation>` — installed commands
  `ooparts-test` and `ooparts-repl`.
- `apps.prolog` and `apps.sat` — SBCL command-line launchers installed as
  `ooparts-prolog` and `ooparts-sat`.
- `apps.default` — the default recipe's REPL.
- `checks.test-all-<implementation>` — one validation target per available
  implementation on the selected system. Individual component apps remain
  available for local development.

The overlay adds each supported library and test system to the corresponding
Lisp package set and exports an `ooparts-<recipe>` wrapper around the recipe's
REPL.

## CI

[GitHub Actions](../.github/workflows/test.yml) runs SBCL, CCL, CLISP, ECL
and ABCL on x86-64 Linux, ARM Linux and ARM macOS. CMUCL, Clasp and MKCL
also run on x86-64 Linux. When changing the pinned implementations, compare
the matrix with `nix eval --json .#checks.x86_64-linux --apply builtins.attrNames`
and the corresponding ARM system attributes.

To reproduce a job on its host system, run

```sh
nix build --keep-going -L .#checks.x86_64-linux.test-all-sbcl
```

[The validation graph](../nix/validation.nix) shares one packaged runtime
among the aggregate suite, terminal probes, continuation reloads and Curry
compilation. The suite measures Curses coverage during its normal run.
Curses and Readline share one writable workspace and ASDF cache for the
isolated PTY processes. Independent derivations can finish even if another
fails. Each job uploads its build log and successful builds include the
reports under `result/`.

SBCL checks layout, licenses and Python test infrastructure once per OS.
The x86-64 Linux SBCL job also uses a 1 MiB control stack, restores a saved
core and runs separate native and portable SAT comparisons, the compiler
audit, ISO driver tests and both ISO term models.

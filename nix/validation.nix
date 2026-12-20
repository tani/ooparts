# One check per host. Independent probes share the packaged all-system runtime.
{ pkgs, lib, src, system, impl, lispProgram, lispCommand, evalForm, mkTest }:
let
  reference = impl == "sbcl" && system == "x86_64-linux";
  driver = { cmucl_binary = "cmucl"; clasp-common-lisp = "clasp"; }.${impl} or impl;
  suite = mkTest (lib.optionalString reference "--dynamic-space-size 2048 --control-stack-size 1") ":coverage t";
  probe = name: inputs: body: pkgs.runCommand "ooparts-${impl}-${name}" {
    nativeBuildInputs = inputs;
  } ''
    export XDG_CACHE_HOME="$TMPDIR/asdf-cache"
    mkdir -p "$out"
    cd ${src}
    ${body}
  '';
  workspace = ''
    cp -R ${src} "$TMPDIR/source"
    cd "$TMPDIR/source"
    chmod -R u+w .
  '';
  # The reference tools compile fresh sources, including a separate portable
  # SAT backend. Keep their ASDF caches isolated from the packaged runtime.
  audit = name: body: probe name [ pkgs.sbcl pkgs.python3 pkgs.stdenv.cc ] ''
    ${workspace}
    export CL_SOURCE_REGISTRY="$PWD//"
    ${body}
  '';
  sat = portable: let
    flags = lib.optionalString portable "--portable-sat";
  in audit (if portable then "sat-portable" else "sat-native") ''
    ${if portable then ''
      python3 tools/lisp.py --portable-sat tools/test.lisp sat
    '' else ''
      sbcl --non-interactive --load tools/sat/compile-clean.lisp
      cp tests/sat/reports/compiler-diagnostics.json "$out/"
    ''}
    python3 tools/sat/differential.py ${flags} --random 1000 --report "$out/results.json"
    python3 tools/sat/proofs.py ${flags} --report "$out/proofs.json"
    ${lib.optionalString portable ''cp -r build/sat "$out/evidence"''}
  '';
  iso = model: audit "iso-${model}" ''
    ${lib.optionalString (model == "native") ''
      ISO_SBCL=sbcl python3 -m unittest discover -s tests/prolog/iso -v
    ''}
    python3 tools/prolog/iso/run.py --strict --jobs 2 --term-model ${model} \
      ${lib.optionalString (model == "native") "--baseline tests/prolog/iso/expectations/baseline.json"} --output "$out"
  '';
  checks = {
    suite = probe "suite" [ pkgs.python3 ] ''
      set -o pipefail
      ${suite}/bin/ooparts-test 2>&1 | tee "$TMPDIR/suite.log"
      python3 tools/curses/coverage.py --implementation ${driver} \
        --log "$TMPDIR/suite.log" --output "$out/coverage.json"
    '';
    terminal = probe "terminal" [ pkgs.python3 ] ''
      ${workspace}
      export JAVA_TOOL_OPTIONS="--add-modules=jdk.incubator.foreign --enable-native-access=ALL-UNNAMED"
      for module in curses readline; do
        python3 tools/"$module"/test-terminal.py --implementation ${driver} --lisp ${lispProgram}
      done
    '';
    continuation = probe "continuation" [] ''
      export OOPARTS_CONT_FIXTURE_FASL="$TMPDIR/fixture.fasl"
      for script in compile-fixture load-fixture; do
        ${lispCommand} \
          ${evalForm ''(require "asdf")''} \
          ${evalForm ''(load "tools/continuation/'"$script"'.lisp")''} \
          ${evalForm ''(uiop:quit 0)''}
      done
      ${lib.optionalString reference ''
        export OOPARTS_CONT_TEST_CORE="$TMPDIR/test.core"
        ${lispCommand} --non-interactive --load tools/continuation/save-core.lisp
        ${lispProgram} --core "$OOPARTS_CONT_TEST_CORE" --noinform --disable-debugger
      ''}
    '';
    curry = probe "curry" [ pkgs.python3 ] ''
      python3 tools/curry/generate-cl.py --check
      export OOPARTS_CURRY_BUILD_DIRECTORY="$TMPDIR/curry/"
      ${lispCommand} \
        ${evalForm ''(load "${src}/tools/curry/compile-clean.lisp")''} \
        ${evalForm ''(uiop:quit 0)''}
    '';
  } // lib.optionalAttrs (impl == "sbcl") {
    layout = probe "layout" [ pkgs.python3 ] ''
      python3 tools/check-layout.py
      python3 -m unittest discover -s tests/curses -v
    '';
  } // lib.optionalAttrs reference {
    sat-native = sat false;
    sat-portable = sat true;
    iso-native = iso "native";
    iso-strict = iso "iso";
  };
in pkgs.linkFarm "ooparts-validation-${impl}" (lib.mapAttrsToList (name: path: { inherit name path; }) checks)

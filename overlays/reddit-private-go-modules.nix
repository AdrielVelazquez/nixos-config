{ reddit }:

# reddit-nix passes each package's private Go modules as a list in `src`. stdenv unpacks
# only the first entry, so the `../<name>` replacement directories are missing when
# `go mod vendor` runs. Copy every source into one directory, the module at
# `<name>/` and its siblings beside it, and build from there.
final: prev:

let
  fixPrivateGoModules =
    name:
    let
      privateGoModules = import "${reddit}/pkgs/${name}/private_go_modules.nix";
      # builtins.fetchGit paths are "<32-char hash>-<name>"; <name> is the replacement directory.
      siblingName =
        path:
        let
          base = builtins.baseNameOf path;
        in
        builtins.substring 33 (builtins.stringLength base - 33) base;
    in
    prev.${name}.overrideAttrs (old: {
      src = final.runCommand "${name}-src" { } (
        ''
          mkdir -p $out/${name}
          cp -R ${builtins.head old.src}/. $out/${name}/
        ''
        + final.lib.concatMapStrings (path: ''
          cp -R ${path} $out/${siblingName path}
        '') privateGoModules.src
        + ''
          chmod -R u+w $out
        ''
      );
      sourceRoot = "${name}-src/${name}";
    });
in
prev.lib.genAttrs [
  "snoologin"
  "infrared"
  "snoodev-system"
  "reddit-shaped-slo"
  "heel"
] fixPrivateGoModules

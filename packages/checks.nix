{
  pkgs,
  nixpkgs,
  system,
  dashlane-cli,
}: let
  unfree = import nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
in {
  # Runs the binary: 6.2649.1 builds but crashes at startup. Also checks the
  # reported version matches flake.lock.
  dcli-smoke = pkgs.runCommand "dcli-smoke" {nativeBuildInputs = [dashlane-cli];} ''
    export HOME="$TMPDIR"
    got="$(dcli --version)"
    want="${dashlane-cli.version}"
    if [ "$got" != "$want" ]; then
      echo "dcli reports '$got' but flake.lock says '$want'" >&2
      exit 1
    fi
    echo "$got" > "$out"
  '';

  # Building is the test: autoPatchelfHook fails when a library is missing.
  snapgene-build = unfree.callPackage ./snapgene.nix {};
}

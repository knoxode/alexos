{
  runCommand,
  dashlane-cli,
}:
# Runs the real binary inside the Nix build sandbox. Upstream has shipped a
# release that builds fine but crashes at startup (6.2649.1), so building is not
# proof enough: a bump PR must execute it. Also fails if the version the binary
# reports differs from the one derived from flake.lock.
runCommand "dcli-smoke" {nativeBuildInputs = [dashlane-cli];} ''
  export HOME="$TMPDIR"
  got="$(dcli --version)"
  want="${dashlane-cli.version}"
  if [ "$got" != "$want" ]; then
    echo "dcli reports '$got' but flake.lock says '$want'" >&2
    exit 1
  fi
  echo "$got" > "$out"
''

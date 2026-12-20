{
  lib,
  stdenvNoCC,
  buildFHSEnv,
  # The flake input `dcli-bin` (a plain file, flake = false) and flake.lock.
  src,
  lockFile,
}: let
  # Version comes from the locked input URL, so bumping the URL in flake.nix
  # (and re-locking) is the only place the version lives.
  lock = builtins.fromJSON (builtins.readFile lockFile);
  url = lock.nodes.dcli-bin.original.url;
  version = lib.removePrefix "v" (builtins.head (
    builtins.match ".*/download/v([0-9][0-9.]*)/.*" url
  ));

  # The release is a `pkg` bundle: a Node runtime with the JS payload appended
  # to the ELF. Never strip or patchelf it (that moves the payload and breaks
  # it), so fixup is disabled and the loader problem is solved with an FHS env.
  unwrapped = stdenvNoCC.mkDerivation {
    pname = "dashlane-cli-unwrapped";
    inherit version src;
    dontUnpack = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 $src $out/libexec/dcli
      runHook postInstall
    '';
  };
in
  buildFHSEnv {
    pname = "dcli";
    inherit version;
    targetPkgs = p: [
      p.glibc
      p.zlib
      p.openssl
      p.stdenv.cc.cc.lib
      p.libsecret
      p.glib
    ];
    runScript = "${unwrapped}/libexec/dcli";
    meta = {
      description = "Dashlane CLI (release binary in an FHS environment)";
      homepage = "https://github.com/Dashlane/dashlane-cli";
      license = lib.licenses.asl20;
      mainProgram = "dcli";
      platforms = ["x86_64-linux"];
    };
  }

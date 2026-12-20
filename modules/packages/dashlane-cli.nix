{
  lib,
  stdenvNoCC,
  buildFHSEnv,
  src,
  lockFile,
}: let
  # The version comes from the locked input URL, so the URL is the only place it lives.
  lock = builtins.fromJSON (builtins.readFile lockFile);
  url = lock.nodes.dcli-bin.original.url;
  version = lib.removePrefix "v" (builtins.head (
    builtins.match ".*/download/v([0-9][0-9.]*)/.*" url
  ));

  # A `pkg` bundle (Node payload appended to the ELF): never strip or patchelf
  # it, so it runs unmodified inside an FHS env instead.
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

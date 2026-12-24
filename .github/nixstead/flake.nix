# Stands in for the private nixstead input in CI, which publishes its whole store.
{
  outputs = {nixpkgs, ...}: {
    packages.x86_64-linux.nixstead = nixpkgs.legacyPackages.x86_64-linux.emptyDirectory;
  };
}

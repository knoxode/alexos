# Plain data, not a module: the leading underscore keeps import-tree away.
{
  # The owner's devices; every account accepts them.
  shared = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvGiyiyLH76R6eCLm+9+aRJOrhhpog2d5JncPtcd/1v powerskater3@gmail.com"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBZ3gqvZ1XNqBKICDp4q3ILJjDbYqEbYteEHK+9wB1FW powerskater3@gmail.com"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOK15SDpqlZl1jB6flTYJpTzOam4mavCmxKGhmwDZTIm powerskater3@gmail.com"
  ];

  # Shared OpenCode server (paperclip on plex) access to the alexos hosts over
  # WireGuard; private key is in Infisical /stacks/paperclip.
  opencodeServer = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBVTvGjW2Uwg2HEBUo8A7vIXMQBUJt0iMRxmn3EDjrys opencode-server@paperclip"
  ];
}

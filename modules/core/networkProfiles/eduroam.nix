{config, ...}: {
  networking.networkmanager.ensureProfiles = {
    profiles.eduroam = {
      connection = {
        id = "eduroam";
        type = "wifi";
        autoconnect = true;
        # Beat any saved test or legacy profile on this SSID in autoconnect
        # arbitration: NM's most-recently-used default also keeps choosing
        # the old profile whenever this profile's activation stalls. Profiles
        # saved by hand default to 0; disable autoconnect on a confirmed
        # obsolete one instead of deleting it (docs/operations).
        autoconnect-priority = 100;
        # Keep retrying unattended (0 = forever). The default of 4 leaves the
        # profile autoconnect-blocked after a short outage, and the next
        # attempt then needs a desktop login to unblock it.
        autoconnect-retries = 0;
      };

      wifi = {
        ssid = "eduroam";
        mode = "infrastructure";
        # 5 GHz-only: band "a" is a hard ban on 2.4 GHz, not a preference
        # (NM has no band-preference knob; the supplicant picks the strongest
        # AP, which lands on congested 2.4 GHz on campus). "" where only
        # 2.4 GHz eduroam exists.
        band = "a";
      };

      wifi-security.key-mgmt = "wpa-eap";

      "802-1x" = {
        # Oxford's 2025-era CAT installer settings: EAP-TTLS with MSCHAPv2
        # inner auth, Remote Access password (NOT the SSO password).
        # The anonymous outer identity is CA-year specific: the 2026 tag
        # (__ox-2026__0723@OX.AC.UK) is rejected outright by the RADIUS
        # that serves the 2025 root (~1s EAP-FAILURE/reason 23), so this is
        # the 2025 tag. Plain identity alone also authenticates, and
        # Oxford may rotate to the 2026 cert exclusively later; swap the
        # tag then (or drop it as a stopgap).
        anonymous-identity = "__ox-2025__0613@OX.AC.UK";
        eap = "ttls";
        identity = "reub0524@ox.ac.uk";
        phase2-auth = "mschapv2";

        # The Oxford eduroam CA is public (distributed via cat.eduroam.org);
        # keep it in the repo rather than sops - wpa_supplicant runs in a
        # systemd chroot that binds /nix/store read-only but cannot see
        # /run/secrets.d, so a sops-backed path never loads ("EAP-TTLS:
        # Failed to initialize SSL").
        ca-cert = "${./eduroam-ca.pem}";
        # NM keyfile property is plural ("altsubject-matches"); a single
        # element is fine as a plain string.
        altsubject-matches = "DNS:radius.ox.ac.uk";

        # System-owned password (password-flags 0, the default): NM keeps it
        # in the generated keyfile under /run/NetworkManager (root 0600,
        # rebuilt each boot from sops), so (re)associations never ask a
        # secret agent. An agent-owned password made every reconnect depend
        # on a registered agent; without one NM prompted on the desktop or
        # recorded "no secrets" and blocked autoconnect until a login.
        password = "$EDUROAM_PASSWORD";
      };

      ipv4.method = "auto";
      ipv6.method = "auto";
    };

    # ensureProfiles substitutes $EDUROAM_PASSWORD from this root-only file.
    environmentFiles = [config.sops.templates."eduroam.env".path];
  };

  sops.templates."eduroam.env".content = ''
    EDUROAM_PASSWORD=${config.sops.placeholder."eduroam/password"}
  '';
}

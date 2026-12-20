#!/usr/bin/env python3
# Rehearses alexos-secure-boot in a throwaway VM. Changes nothing on the host.
#
# - Builds the rehearsal image (flake package secure-boot-rehearsal), boots it
#   under QEMU/KVM with blank OVMF variables (Setup Mode) and no real disks.
# - Stages: check, enrol, reboot with Secure Boot on, eac-gaming boots, a newly
#   copied kernel gets signed, and an unsigned default kernel is refused.
# - Prints a results table and exits non-zero if a stage failed.
# - Run: nix shell nixpkgs#python3 -c python3 scripts/secure-boot-rehearsal.py --key <private key matching
#   modules/packages/secure-boot-rehearsal-key.pub>
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PORT = 2222
# The rehearsal image has a small ESP; the real hosts have several hundred MB free.
FREE = "ALEXOS_SB_MIN_FREE_MB=50"
results = []


def run(cmd, **kw):
    return subprocess.run(cmd, text=True, capture_output=True, **kw)


def nix_out(attr):
    r = run(["nix", "build", "--no-link", "--print-out-paths", "--inputs-from", str(REPO), attr])
    if r.returncode:
        sys.exit(f"nix build {attr} failed:\n{r.stderr[-600:]}")
    return Path(r.stdout.strip().splitlines()[-1])


def record(stage, ok, detail=""):
    results.append((stage, "pass" if ok else "FAIL", detail.strip().replace("\n", " | ")[-240:]))
    print(f"[{'pass' if ok else 'FAIL'}] {stage}: {detail.strip()[-200:]}", flush=True)


class VM:
    def __init__(self, tools, image, vars_file, workdir, key, tag):
        self.key, self.log = key, workdir / f"serial-{tag}.log"
        code = tools["ovmf"] / "FV/OVMF_CODE.fd"
        self.proc = subprocess.Popen(
            [str(tools["qemu"] / "bin/qemu-system-x86_64"), "-machine", "q35,smm=on,accel=kvm", "-cpu", "host",
             "-smp", "2", "-m", "2048",
             "-global", "driver=cfi.pflash01,property=secure,value=on",
             "-drive", f"if=pflash,format=raw,unit=0,file={code},readonly=on",
             "-drive", f"if=pflash,format=raw,unit=1,file={vars_file}",
             "-drive", f"file={image},if=none,id=d0,format=qcow2", "-device", "virtio-blk-pci,drive=d0",
             "-netdev", f"user,id=n0,hostfwd=tcp:127.0.0.1:{PORT}-:22", "-device", "virtio-net-pci,netdev=n0",
             "-serial", f"file:{self.log}", "-display", "none", "-monitor", "none"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def ssh(self, cmd, timeout=90):
        argv = ["ssh", "-F", "/dev/null", "-i", str(self.key), "-p", str(PORT), "-o", "StrictHostKeyChecking=no",
                "-o", "UserKnownHostsFile=/dev/null", "-o", "BatchMode=yes", "-o", "ConnectTimeout=4",
                "root@127.0.0.1", cmd]
        try:
            return run(argv, timeout=timeout)
        except subprocess.TimeoutExpired:
            return subprocess.CompletedProcess(argv, 255, "", "timeout")

    def wait_up(self, seconds):
        end = time.time() + seconds
        while time.time() < end and self.proc.poll() is None:
            if self.ssh("true", 15).returncode == 0:
                return True
            time.sleep(4)
        return False

    def wait_down(self, seconds=90):
        end = time.time() + seconds
        while time.time() < end:
            if self.ssh("true", 10).returncode != 0:
                return True
            time.sleep(2)
        return False

    def serial_tail(self, n=6):
        try:
            return " | ".join(l.strip() for l in self.log.read_text(errors="replace").splitlines()[-n:] if l.strip())
        except OSError:
            return ""

    def stop(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(20)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--key", required=True, help="private key for root in the rehearsal image")
    args = ap.parse_args()
    key = Path(args.key).expanduser()

    tools = {"qemu": nix_out("nixpkgs#qemu"), "ovmf": nix_out("nixpkgs#OVMFFull.fd")}
    image_dir = nix_out(f"{REPO}#secure-boot-rehearsal")
    base = next(image_dir.glob("*.qcow2"))
    work = Path(tempfile.mkdtemp(prefix="sb-rehearsal-"))
    vars_file = work / "vars.fd"
    shutil.copy(tools["ovmf"] / "FV/OVMF_VARS.fd", vars_file)
    vars_file.chmod(0o644)
    disk = work / "disk.qcow2"
    run([str(tools["qemu"] / "bin/qemu-img"), "create", "-q", "-f", "qcow2", "-b", str(base), "-F", "qcow2", str(disk)], check=True)

    vm = VM(tools, disk, vars_file, work, key, "1")
    try:
        up = vm.wait_up(300)
        record("first boot", up, "" if up else vm.serial_tail())
        if not up:
            return

        r = vm.ssh(f"{FREE} alexos-secure-boot check")
        ok = r.returncode == 0 and "Setup Mode:    yes" in r.stdout
        record("check (read-only)", ok, r.stdout if not ok else "Setup Mode yes, no blockers")

        r = vm.ssh(f"{FREE} alexos-secure-boot enroll")
        record("enroll without --yes only prints the plan", r.returncode == 0 and "Plan" in r.stdout and "Enrolled" not in r.stdout)

        r = vm.ssh(f"{FREE} alexos-secure-boot enroll --yes", 300)
        record("enroll --yes", r.returncode == 0 and "Enrolled" in r.stdout, r.stdout[-300:] + r.stderr[-300:])

        r = vm.ssh("alexos-secure-boot verify")
        record("verify after enrol (kernels signed)", "UNSIGNED" not in r.stdout and "own key" in r.stdout, r.stdout)

        vm.ssh("systemctl reboot", 20)
        vm.wait_down()
        up = vm.wait_up(300)
        sb = vm.ssh("bootctl status 2>/dev/null | grep -i 'secure boot'").stdout.strip() if up else ""
        kernel = vm.ssh("uname -r").stdout.strip() if up else ""
        record("reboot with Secure Boot on, BORE kernel (own signature)",
               up and "enabled" in sb and "eac" not in kernel, f"{sb} kernel={kernel}" if up else vm.serial_tail())
        if not up:
            return

        entry = vm.ssh("bootctl list --json=short").stdout
        ids = [e["id"] for e in json.loads(entry) if "eac-gaming" in json.dumps(e).lower()] if entry else []
        vm.ssh(f"bootctl set-oneshot {ids[0]}" if ids else "false", 30)
        vm.ssh("systemctl reboot", 20)
        vm.wait_down()
        up = vm.wait_up(300)
        kernel = vm.ssh("uname -r").stdout.strip() if up else ""
        lock = vm.ssh("grep -o lockdown=integrity /proc/cmdline").stdout.strip() if up else ""
        record("eac-gaming boots under Secure Boot (CachyOS signature)", up and "eac" in kernel and bool(lock), f"kernel={kernel} {lock}" if up else vm.serial_tail())
        if not up:
            return

        # Back on the default entry, a freshly copied unsigned kernel gets signed by the hook.
        vm.ssh("systemctl reboot", 20)
        vm.wait_down()
        vm.wait_up(300)
        r = vm.ssh("cd /boot/EFI/nixos && src=$(ls *bzImage.efi | head -n 1) && cp $src zz-rehearsal-bzImage.efi && sbattach --remove zz-rehearsal-bzImage.efi && alexos-secure-boot sign && alexos-secure-boot verify | grep zz-rehearsal", 120)
        record("sign signs a new unsigned kernel", "own key" in r.stdout, r.stdout + r.stderr[-200:])
        vm.ssh("rm -f /boot/EFI/nixos/zz-rehearsal-bzImage.efi")

        # Enforcement: strip the signature from the default kernel; it must be refused.
        entries = json.loads(vm.ssh("bootctl list --json=short").stdout or "[]")
        default = next((e for e in entries if e.get("isDefault")), None)
        kernel_path = default.get("linux") if default else None
        r = vm.ssh(f"sbattach --remove /boot{kernel_path} && sync") if kernel_path else None
        record("strip signature from the default kernel", bool(r) and r.returncode == 0, kernel_path or "no default entry found")
        vm.ssh("systemctl reboot", 20)
        vm.wait_down()
        up = vm.wait_up(120)
        record("unsigned default kernel is refused", not up, "booted anyway" if up else vm.serial_tail(3))
    finally:
        vm.stop()
        shutil.rmtree(work, ignore_errors=True)


try:
    main()
finally:
    print("\nstage | result | detail")
    for row in results:
        print(" | ".join(row))
sys.exit(0 if results and all(r[1] == "pass" for r in results) else 1)

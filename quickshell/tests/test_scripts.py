#!/usr/bin/env python3
"""Tests funcionales para los scripts del panel de ajustes de quickshell.

Ejecutar:
    python3 quickshell/tests/test_scripts.py
o, desde la raíz del repo:
    python3 -m pytest quickshell/tests/test_scripts.py  (si pytest está instalado)
"""
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(ROOT, "settings-panel", "scripts")
SHELL_SCRIPTS = os.path.join(ROOT, "shell", "scripts")
NIRI_CONF = os.path.join(os.path.expanduser("~"), ".config", "niri", "conf.d")
KEYBINDS = os.path.join(NIRI_CONF, "keybinds.kdl")


def run(*args, **kw):
    return subprocess.run(list(args), capture_output=True, text=True, **kw)


class TestNiriBinds(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.path = os.path.join(self.tmp, "keybinds.kdl")
        shutil.copyfile(KEYBINDS, self.path)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_dump_parses(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "dump", self.path)
        self.assertEqual(r.returncode, 0, r.stderr)
        data = json.loads(r.stdout)
        self.assertIn("binds", data)
        self.assertGreater(len(data["binds"]), 0)
        self.assertTrue(all("line" in b and "key" in b for b in data["binds"]))

    def test_dump_does_not_mutate_file(self):
        before = open(self.path, "rb").read()
        run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "dump", self.path)
        after = open(self.path, "rb").read()
        self.assertEqual(before, after)

    def test_set_roundtrip(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "dump", self.path)
        data = json.loads(r.stdout)
        bind = data["binds"][0]
        line = bind["line"]
        payload = json.dumps({"key": bind["key"], "flags": bind["flags"],
                              "actions": bind["actions"]})
        r2 = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "set",
                 self.path, str(line), payload)
        self.assertEqual(r2.returncode, 0, r2.stderr)
        data2 = json.loads(r2.stdout)
        self.assertEqual(data2["binds"][0]["key"], bind["key"])

    def test_invalid_payload_rejected(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "dump", self.path)
        data = json.loads(r.stdout)
        line = data["binds"][0]["line"]
        bad = json.dumps({"key": bind_key(data), "flags": {}, "actions": [
            {"kind": "niri", "command": "spawn", "args": ["sh; rm -rf /"]}]})
        r2 = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "set",
                 self.path, str(line), bad)
        self.assertNotEqual(r2.returncode, 0)

    def test_add_and_remove(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "dump", self.path)
        data = json.loads(r.stdout)
        cat = data["binds"][0]["category"]
        payload = json.dumps({"key": "Mod+F12", "flags": {}, "actions": [
            {"kind": "niri", "command": "close-window", "args": []}],
            "category": cat})
        r2 = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "add",
                 self.path, payload)
        self.assertEqual(r2.returncode, 0, r2.stderr)
        data2 = json.loads(r2.stdout)
        new_bind = [b for b in data2["binds"] if b["key"] == "Mod+F12"]
        self.assertEqual(len(new_bind), 1)
        line = new_bind[0]["line"]
        r3 = run("python3", os.path.join(SCRIPTS, "niri-binds.py"), "remove",
                 self.path, str(line))
        self.assertEqual(r3.returncode, 0, r3.stderr)
        data3 = json.loads(r3.stdout)
        self.assertFalse(any(b["key"] == "Mod+F12" for b in data3["binds"]))


def bind_key(data):
    return data["binds"][0]["key"]


class TestNiriSet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.conf = os.path.join(self.tmp, "conf.d")
        os.makedirs(self.conf)
        self.path = os.path.join(self.conf, "test.kdl")
        with open(self.path, "w") as f:
            f.write('layout {\n    gaps 8\n    // off\n}\n')

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_set_existing_value(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-set.py"),
                self.tmp, "test.kdl", "layout", "gaps", "16")
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(self.path) as f:
            self.assertIn("gaps 16", f.read())

    def test_invalid_token_rejected(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-set.py"),
                self.tmp, "test.kdl", "layout", "gaps", "8; rm -rf /")
        self.assertNotEqual(r.returncode, 0)

    def test_invalid_key_rejected(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-set.py"),
                self.tmp, "test.kdl", "layout", "gaps;evil", "16")
        self.assertNotEqual(r.returncode, 0)


class TestToggleGamingMode(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.target = os.path.join(self.tmp, "animations.kdl")
        self.env = dict(os.environ, NIRI_ANIMATIONS_FILE=self.target)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_on_off(self):
        script = os.path.join(SHELL_SCRIPTS, "toggle_gaming_mode.sh")
        r = run("sh", script, "on", env=self.env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.exists(self.target))
        with open(self.target) as f:
            content = f.read()
        self.assertIn("off", content)
        r2 = run("sh", script, "off", env=self.env)
        self.assertEqual(r2.returncode, 0, r2.stderr)
        with open(self.target) as f:
            content2 = f.read()
        self.assertIn("window-open", content2)

    def test_invalid_arg(self):
        script = os.path.join(SHELL_SCRIPTS, "toggle_gaming_mode.sh")
        r = run("sh", script, "maybe", env=self.env)
        self.assertNotEqual(r.returncode, 0)


class TestNiriDump(unittest.TestCase):
    def test_dump_runs(self):
        r = run("python3", os.path.join(SCRIPTS, "niri-dump.py"),
                os.path.join(os.path.expanduser("~"), ".config", "niri"))
        self.assertEqual(r.returncode, 0, r.stderr)
        data = json.loads(r.stdout)
        self.assertIsInstance(data, dict)
        self.assertGreater(len(data), 0)


class TestCursorSync(unittest.TestCase):
    def test_dry_run(self):
        home = tempfile.mkdtemp()
        # minimal cursor.kdl
        confd = os.path.join(home, ".config", "niri", "conf.d")
        os.makedirs(confd)
        with open(os.path.join(confd, "cursor.kdl"), "w") as f:
            f.write('cursor {\n    xcursor-theme "Adwaita"\n    xcursor-size 24\n}\n')
        r = run("python3", os.path.join(SCRIPTS, "cursor-sync.py"),
                "--home", home, "--dry")
        self.assertEqual(r.returncode, 0, r.stderr)
        shutil.rmtree(home, ignore_errors=True)


class TestSettingsPanelSh(unittest.TestCase):
    def test_invalid_action_rejected(self):
        r = run("bash", os.path.join(SCRIPTS, "settings-panel.sh"), "evil")
        self.assertNotEqual(r.returncode, 0)


class TestBluenight(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.env = dict(os.environ, XDG_RUNTIME_DIR=self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_state_without_daemon(self):
        r = run("sh", os.path.join(SHELL_SCRIPTS, "bluenight.sh"), "state",
                env=self.env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), "off")

    def test_off_without_daemon(self):
        r = run("sh", os.path.join(SHELL_SCRIPTS, "bluenight.sh"), "off",
                env=self.env)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_missing_xdg_runtime_dir(self):
        env = dict(os.environ)
        env.pop("XDG_RUNTIME_DIR", None)
        r = run("sh", os.path.join(SHELL_SCRIPTS, "bluenight.sh"), "state",
                env=env)
        self.assertNotEqual(r.returncode, 0)

    def test_no_args(self):
        r = run("sh", os.path.join(SHELL_SCRIPTS, "bluenight.sh"), env=self.env)
        self.assertNotEqual(r.returncode, 0)


class TestNmSetPsk(unittest.TestCase):
    @unittest.skipUnless(shutil.which("nmcli") is not None, "nmcli no disponible")
    def test_save_psk(self):
        safe = "FAKESSID_NMSETPSK"
        subprocess.run(["nmcli", "connection", "delete", safe],
                       capture_output=True)
        r = subprocess.run(["nmcli", "connection", "add", "type", "wifi",
                            "con-name", safe, "ssid", safe,
                            "wifi-sec.key-mgmt", "wpa-psk"],
                           capture_output=True, text=True)
        if r.returncode != 0:
            self.skipTest("no se pudo crear perfil de prueba")
        try:
            env = dict(os.environ, QSPW="helpersecret999")
            r2 = subprocess.run(
                ["python3", os.path.join(SHELL_SCRIPTS, "nm-set-psk.py"), safe],
                capture_output=True, text=True, env=env)
            self.assertEqual(r2.returncode, 0, r2.stderr)
            r3 = subprocess.run(["nmcli", "-s", "-g",
                                 "802-11-wireless-security.psk",
                                 "connection", "show", safe],
                                capture_output=True, text=True)
            self.assertIn("helpersecret999", r3.stdout)
        finally:
            subprocess.run(["nmcli", "connection", "delete", safe],
                           capture_output=True)


class TestSettingsPanelLive(unittest.TestCase):
    @unittest.skipUnless(shutil.which("qs") is not None, "qs no disponible")
    def test_toggle_with_live_instance(self):
        proc = subprocess.Popen(
            ["qs", "-c", "settings-panel"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for _ in range(50):
                r = subprocess.run(
                    ["qs", "-c", "settings-panel", "ipc", "call", "panel", "ping"],
                    capture_output=True, text=True)
                if r.returncode == 0:
                    break
                time.sleep(0.1)
            else:
                self.skipTest("el panel no arranco a tiempo")
            r2 = subprocess.run(
                ["bash", os.path.join(SCRIPTS, "settings-panel.sh"), "toggle"],
                capture_output=True, text=True, timeout=10)
            self.assertEqual(r2.returncode, 0, r2.stderr)
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    unittest.main(verbosity=2)

"""Exercise the actual shell smoke test without installing an app."""
import os
import pathlib
import subprocess
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).with_name("android_rc_emulator_smoke.sh").resolve()
ADB = """#!/usr/bin/env bash
case "$*" in
  'shell getconf PAGE_SIZE') echo "${MOCK_PAGE:-16384}";;
  'shell getprop ro.build.version.sdk') echo 35;;
  'install '*) echo Success;;
  'shell am start -W -n '*) echo 'Status: ok';;
  'shell pidof '*) [[ "$MOCK_CASE" != dead ]] && echo 123 || exit 1;;
  'shell dumpsys activity activities') [[ "$MOCK_CASE" != background ]] && echo 'topResumedActivity: fr.autoclair.autoclair_app/.MainActivity' || echo 'topResumedActivity: com.android.launcher';;
  'logcat -d -b crash') [[ "$MOCK_CASE" == crash ]] && echo 'fr.autoclair.autoclair_app FATAL EXCEPTION' || true;;
  'exec-out screencap -p') printf png;;
  *) :;;
esac
""".replace("\\${", "${")
class Smoke(unittest.TestCase):
    def run_case(self, case, page="16384"):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            for name, content in {"adb": ADB, "sleep": "#!/bin/sh\\nexit 0\\n".replace("\\n", "\n")}.items():
                path = root / name
                path.write_text(content)
                path.chmod(0o755)
            env = dict(os.environ, PATH=tmp + os.pathsep + os.environ["PATH"], MOCK_CASE=case, MOCK_PAGE=page)
            out = root / "evidence"
            result = subprocess.run(["bash", str(SCRIPT), "16384", "fake.apk", str(out)], env=env, capture_output=True, text=True)
            self.assertTrue((out / "logcat-tail.txt").exists())
            return result.returncode, (out / "result.txt").read_text()
    def test_pass(self):
        rc, message = self.run_case("pass")
        self.assertEqual(rc, 0)
        self.assertIn("PASS", message)
    def test_wrong_page(self):
        rc, message = self.run_case("pass", "4096")
        self.assertNotEqual(rc, 0)
        self.assertIn("page-size", message)
    def test_failures_preserved(self):
        for case, stage in [("dead", "foreground"), ("background", "foreground"), ("crash", "crash-check")]:
            with self.subTest(case=case):
                rc, message = self.run_case(case)
                self.assertNotEqual(rc, 0)
                self.assertIn(stage, message)
if __name__ == "__main__":
    unittest.main()

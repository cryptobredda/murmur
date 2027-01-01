import io
import json
import subprocess
from unittest.mock import patch
from boot_simulator import BOOT_TIMEOUT, boot_simulator
import struct
import tempfile
import unittest
import wave
from pathlib import Path
from speech_evidence import REFERENCE, result, validate_fixture, word_error_rate

class SpeechEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.audio = self.root / "ID.wav"
        self.fixture = self.root / "fixture.json"
        self.journal = self.root / "journal.json"
        self.out = self.root / "result.json"
    def tearDown(self):
        self.temp.cleanup()
    def make_wav(self, rate=16000, channels=1, frames=48000, amplitude=2000):
        with wave.open(str(self.audio), "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(2)
            w.setframerate(rate)
            w.writeframes(struct.pack("<h", amplitude) * frames * channels)
    def prepare(self, raw=REFERENCE, status="complete"):
        self.make_wav()
        self.fixture.write_text(json.dumps(validate_fixture(self.audio)), encoding="utf-8")
        self.journal.write_text(json.dumps({"entries":[{"id":"ID","raw":raw,"text":raw,"status":status,"note":""}]}), encoding="utf-8")
    def test_fixture_valid(self):
        self.make_wav()
        self.assertEqual(validate_fixture(self.audio)["duration"], 3)
    def test_silence_rejected(self):
        self.make_wav(amplitude=0)
        with self.assertRaises(ValueError): validate_fixture(self.audio)
    def test_wrong_rate_rejected(self):
        self.make_wav(rate=8000)
        with self.assertRaises(ValueError): validate_fixture(self.audio)
    def test_short_rejected(self):
        self.make_wav(frames=16000)
        with self.assertRaises(ValueError): validate_fixture(self.audio)
    def test_truncated_rejected(self):
        self.make_wav()
        self.audio.write_bytes(self.audio.read_bytes()[:-16])
        with self.assertRaises(ValueError): validate_fixture(self.audio)
    def test_stereo_rejected(self):
        self.make_wav(channels=2)
        with self.assertRaises(ValueError): validate_fixture(self.audio)
    def test_wer(self):
        self.assertEqual(word_error_rate("one two three", "one three"), 1/3)
        self.assertEqual(word_error_rate("Blue notebook!", "blue notebook"), 0)
    def test_result_valid(self):
        self.prepare()
        self.assertEqual(result(self.journal,self.fixture,"ID",0,self.out)["wordErrorRate"], 0)
    def test_result_nonzero_exit(self):
        self.prepare()
        with self.assertRaises(ValueError): result(self.journal,self.fixture,"ID",65,self.out)
        self.assertEqual(json.loads(self.out.read_text())["xcodeExit"], 65)
    def test_failed_recognizer_still_records_original_audio_integrity(self):
        self.prepare(raw="", status="saved")
        with self.assertRaises(ValueError): result(self.journal,self.fixture,"ID",65,self.out)
        actual=json.loads(self.out.read_text())
        self.assertEqual(actual["status"], "saved")
        self.assertTrue(actual["sourceWavUnchanged"])
        self.assertEqual(actual["wordErrorRate"], 1)
    def test_result_bad_text(self):
        self.prepare(raw="wrong")
        with self.assertRaises(ValueError): result(self.journal,self.fixture,"ID",0,self.out)
    def test_result_wrong_status(self):
        self.prepare(status="saved")
        with self.assertRaises(ValueError): result(self.journal,self.fixture,"ID",0,self.out)
    def test_result_modified_audio(self):
        self.prepare()
        self.audio.write_bytes(self.audio.read_bytes() + b"x")
        with self.assertRaises(ValueError): result(self.journal,self.fixture,"ID",0,self.out)
        self.assertFalse(json.loads(self.out.read_text())["sourceWavUnchanged"])
class SimulatorBootTests(unittest.TestCase):
    def test_finished_boot_does_not_require_appearance(self):
        with patch("boot_simulator.subprocess.run", side_effect=[
            subprocess.CompletedProcess([], 0), subprocess.CompletedProcess([], 0)
        ]) as run:
            self.assertEqual(boot_simulator("device", io.StringIO()), 0)
            self.assertEqual(run.call_count, 2)
            self.assertEqual(run.call_args.args[0], ["xcrun", "simctl", "bootstatus", "device", "-b"])
            self.assertEqual(run.call_args.kwargs["timeout"], BOOT_TIMEOUT)
            self.assertNotIn("appearance", str(run.call_args_list))

    def test_boot_timeout_remains_infrastructure_failure(self):
        log = io.StringIO()
        with patch("boot_simulator.subprocess.run", side_effect=[
            subprocess.CompletedProcess([], 0),
            subprocess.TimeoutExpired(["bootstatus"], BOOT_TIMEOUT)
        ]):
            self.assertEqual(boot_simulator("device", log), 75)
            self.assertIn("TimeoutExpired", log.getvalue())

    def test_already_booted_exact_device_accepted(self):
        with patch("boot_simulator.subprocess.run", side_effect=[
            subprocess.CompletedProcess([], 1), subprocess.CompletedProcess([], 0)
        ]), patch("boot_simulator.subprocess.check_output",
                  return_value=b'{"devices":{"runtime":[{"udid":"device"}]}}'):
            self.assertEqual(boot_simulator("device", io.StringIO()), 0)

    def test_wrong_device_rejected(self):
        with patch("boot_simulator.subprocess.run",
                   return_value=subprocess.CompletedProcess([], 1)) as run, patch(
                       "boot_simulator.subprocess.check_output",
                       return_value=b'{"devices":{"runtime":[{"udid":"other"}]}}'):
            self.assertEqual(boot_simulator("device", io.StringIO()), 75)
            self.assertEqual(run.call_count, 1)

if __name__ == "__main__":
    unittest.main()

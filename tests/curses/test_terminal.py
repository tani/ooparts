"""Check the scope of the Darwin PTY restoration exception."""
import runpy
import sys
import termios
import unittest
from pathlib import Path
from unittest.mock import patch

probe = Path(__file__).resolve().parents[2] / 'tools/curses/test-terminal.py'
matches = runpy.run_path(str(probe))['tty_settings_match']


class TerminalRestoration(unittest.TestCase):
    def test_pending_input(self):
        original = [11010, 3, 19200, 1483, 9600, 9600, []]
        restored = original.copy()
        restored[3] |= 0x20000000
        with patch.object(termios, 'PENDIN', 0x20000000), patch.object(sys, 'platform', 'darwin'):
            self.assertTrue(matches(original, restored))
            self.assertTrue(matches(restored, original))
            changed = restored.copy()
            changed[3] ^= termios.ECHO
            self.assertFalse(matches(original, changed))
            changed = restored.copy()
            changed[0] ^= termios.ISTRIP
            self.assertFalse(matches(original, changed))
        with patch.object(sys, 'platform', 'linux'):
            self.assertFalse(matches(original, restored))

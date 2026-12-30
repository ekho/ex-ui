import hashlib
from pathlib import Path
import tempfile
import unittest

import alpine


class AlpineTest(unittest.TestCase):
    def test_refuses_unmatched_recipe_and_changed_patch(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            installed = root / 'installed'
            installed.write_text('P:tool-libs\no:tool\nc:' + 'a'*40 + '\n')
            lock = root / 'lock'
            lock.write_text('[tool ' + 'b'*40 + ']\n')
            with self.assertRaisesRegex(ValueError, 'recipe mismatch'):
                alpine.inputs(installed, lock)
            patch = root / 'fix.patch'
            patch.write_text('changed')
            with self.assertRaisesRegex(ValueError, 'checksum mismatch'):
                alpine.verify(patch, hashlib.sha512(b'original').hexdigest())

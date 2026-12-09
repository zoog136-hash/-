"""Fixture tests for tools/gd_duplicate_declarations.py."""
import importlib.util
from pathlib import Path
import unittest

SPEC = importlib.util.spec_from_file_location('dup', Path(__file__).parents[1] / 'tools/gd_duplicate_declarations.py')
DUP = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(DUP)


class GdDuplicateDeclarationsTest(unittest.TestCase):
    def test_merge_skew_duplicate_const_is_found(self):
        text = 'extends SceneTree\nconst PRESENCE = preload("a.gd")\nconst A = 1\nconst PRESENCE = preload("a.gd")\n'
        found = DUP.duplicates(text)
        self.assertEqual([(p['name'], p['line'], p['first_line']) for p in found], [('PRESENCE', 4, 2)])

    def test_every_top_level_kind_and_annotations(self):
        text = ('@export var speed := 1\nvar speed := 2\nstatic func make() -> void:\n\tpass\n'
                'func make() -> void:\n\tpass\nsignal done\nsignal done\nenum Kind {A}\nconst Kind = 1\n'
                'class_name One\nclass_name Two\n')
        names = sorted(p['name'] for p in DUP.duplicates(text))
        self.assertEqual(names, ['Kind', 'class_name', 'done', 'make', 'speed'])

    def test_inner_class_members_and_strings_are_not_top_level(self):
        text = ('const A = 1\nclass Inner:\n\tconst A = 2\n\tfunc f() -> void:\n\t\tpass\nfunc f() -> void:\n\tpass\n'
                '## doc\nvar doc := """\nconst A = 3\n"""\n# const A = 4\n')
        self.assertEqual(DUP.duplicates(text), [])


if __name__ == '__main__':
    unittest.main()

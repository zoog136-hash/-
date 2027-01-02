"""Staging preserves inputs and rejects missing/escaping required resources."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest
from unittest import mock
import contextlib
import io
import os
import sys
import json
import os
import time
import re
from threading import Barrier

SPEC = importlib.util.spec_from_file_location('ci_core', Path(__file__).parents[1]/'tools/ci_core.py')
CORE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CORE)


class CoreParallelTest(unittest.TestCase):
    def test_groups_run_once_in_order_with_separate_project_writes(self):
        checks = [('shared_first', []), ('loading_screen_test', []),
                  ('shared_second', ['--cached-frames']), ('obstacle_detour_test', []),
                  ('character_account_route_main_test', [])]
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory)
            (stage / '.godot').mkdir()
            (stage / '.godot/imported.txt').write_text('verified stage fixture')
            barrier = Barrier(2)
            calls = {'shared': [], 'isolated': []}

            def execute(name, args, project):
                group = 'shared' if project == stage else 'isolated'
                calls[group].append((name, args))
                if name == 'loading_screen_test':
                    self.assertEqual((project / '.godot/imported.txt').read_text(), 'verified stage fixture')
                    (project / 'isolated-write.txt').write_text('isolated')
                    barrier.wait(timeout=10)
                if name == 'shared_first':
                    barrier.wait(timeout=10)
                    self.assertFalse((project / 'isolated-write.txt').exists())

            CORE.run_core_checks(checks, stage, execute, parallel_isolated=True)
            self.assertEqual(calls['shared'], [checks[0], checks[2]])
            self.assertEqual(calls['isolated'], [checks[1], checks[3], checks[4]])

    def test_failed_stage_copy_runs_the_complete_original_order(self):
        checks = [('shared_first', []), ('loading_screen_test', []),
                  ('obstacle_detour_test', []), ('shared_second', [])]
        calls = []
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory)
            with mock.patch.object(CORE.shutil, 'copytree', side_effect=OSError('fixture disk full')):
                CORE.run_core_checks(checks, stage, lambda n, a, p: calls.append((n, a, p)), True)
        self.assertEqual(calls, [(name, args, stage) for name, args in checks])

    def test_shared_lanes_keep_order_and_cover_every_check(self):
        checks = [('s1', []), ('loading_screen_test', []), ('s2', []), ('s3', []),
                  ('s4', []), ('obstacle_detour_test', []), ('s5', [])]
        calls = {}
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory) / 'stage'
            stage.mkdir()

            def execute(name, args, project):
                calls.setdefault(project, []).append(name)

            CORE.run_core_checks(checks, stage, execute, parallel_isolated=True, shared_lanes=3)
        self.assertEqual(calls[stage], ['s1', 's2'])
        lanes = sorted(v for k, v in calls.items() if k != stage)
        self.assertEqual(lanes, [['loading_screen_test', 'obstacle_detour_test'], ['s3', 's4'], ['s5']])

    def test_failed_isolated_check_fails_the_gate(self):
        checks = [('shared_first', []), ('loading_screen_test', [])]

        def execute(name, _args, _project):
            if name == 'loading_screen_test':
                raise RuntimeError('isolated failure')

        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(RuntimeError, 'isolated failure'):
                CORE.run_core_checks(checks, Path(directory), execute, parallel_isolated=True)


class CoreStageTest(unittest.TestCase):
    def test_current_source_placement_identities_join_actor_scope(self):
        files = {
            'data/maps/source_map_runtime.json': {'maps':{'aden_world':{'gameplay_snapshot':'res://data/current.json'}}},
            'data/current.json': {'gameplay':{'monster_spawn':[{'monster_types':['Authored']}] }},
            'data/combat_animation_profiles.json': {'profiles':{}},
            'data/monsters/source3_map_spawns.json': {'rows':[{'map_id':'aden_world','game_source_id':'source:current'}, {'map_id':'other','game_source_id':'source:other'}]},
            'data/monsters/reviewed_source_monsters.json': {'records':[
                {'sourceId':'source:current','name':'Current NPC','source_portrait':'res://assets/monsters/reviewed_source/current/portrait.png'},
                {'sourceId':'source:other','name':'Other NPC','source_portrait':'res://assets/monsters/reviewed_source/other/portrait.png'}]},
        }
        result=CORE.current_actor_scope(lambda p:json.dumps(files[p]).encode(), lambda p:p in files)
        self.assertIn('assets/monsters/reviewed_source/current/portrait.png',result['paths'])
        self.assertNotIn('assets/monsters/reviewed_source/other/portrait.png',result['paths'])
        self.assertIn('Current NPC',result['monster_names'])

    def fixture(self, root):
        files = {
            'project.godot':'config_version=5\n',
            'Main.tscn':'[ext_resource type="Texture2D" path="res://assets/live.png"]\n[ext_resource path="res://docs/runtime.txt"]\n',
            'scripts/main.gd':'const DATA = "res://data/live.json"\nconst FLAGS = "res://data/pr122_transform_motion_scope.json"\nconst SHADER = preload("res://shaders/live.gdshader")\n',
            'shaders/live.gdshader':'shader_type canvas_item;\n',
            'data/live.json':'{"frames":"res://assets/live.tres"}',
            'data/unused-review.json':'{"review":"res://assets/review.png"}',
            'data/pr122_transform_motion_scope.json':'{"schema":"pr122-transform-motion-scope-v1","actor_kind":"transform","review":"res://data/unused-review.json"}',
            'assets/live.tres':'[gd_resource type="SpriteFrames" format=3]\n[ext_resource type="Texture2D" path="res://assets/pose.png"]\n[resource]\nmetadata/review="res://data/unused-review.json"\n',
            'assets/live.png':'opaque test byte fixture, never game art',
            'assets/pose.png':'second immutable test byte fixture',
            'assets/review.png':'unused review fixture',
            'docs/runtime.txt':'runtime-linked document fixture',
            'addons/production/plugin.gd':'extends EditorPlugin\n',
            'tests/qa_class_selection.gd':'extends RefCounted\n',
            'tests/source_ui_copy_policy_gl_test.gd':'extends SceneTree\n',
            'tests/source_particle_vertex_color_gl_test.gd':'extends SceneTree\n',
        }
        files.update({'tests/'+name+'.gd':'extends SceneTree\n' for name,_ in CORE.CHECKS})
        for path,data in files.items():
            p=root/path;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(data)
        subprocess.run(['git','init','-q',str(root)],check=True)
        subprocess.run(['git','-C',str(root),'add','.'],check=True)
        subprocess.run(['git','-C',str(root),'-c','user.name=Fixture','-c','user.email=fixture@example.invalid','commit','-qm','fixture'],check=True)

    def test_reachable_inputs_preserved_without_unused_review_art(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            result=CORE.stage(root,Path(temporary)/'stage')
            selected={r['path'] for r in result['files']}
            self.assertTrue({'assets/live.png','assets/live.tres','assets/pose.png'}<=selected)
            self.assertIn('docs/runtime.txt',selected)
            self.assertIn('addons/production/plugin.gd',selected)
            self.assertIn('shaders/live.gdshader',selected)
            self.assertIn('tests/source_ui_copy_policy_gl_test.gd',selected)
            self.assertIn('tests/source_particle_vertex_color_gl_test.gd',selected)
            self.assertNotIn('assets/review.png',selected)
            self.assertEqual((root/'data/pr122_transform_motion_scope.json').read_bytes(),(Path(temporary)/'stage/data/pr122_transform_motion_scope.json').read_bytes())
            self.assertEqual((root/'assets/pose.png').read_bytes(),(Path(temporary)/'stage/assets/pose.png').read_bytes())

    def test_linux_import_profile_never_edits_production_settings(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            original='config_version=5\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n'
            (root/'project.godot').write_text(original)
            result=CORE.stage(root,Path(temporary)/'stage')
            self.assertEqual((root/'project.godot').read_text(),original)
            self.assertIn('import_etc2_astc=false',(Path(temporary)/'stage/project.godot').read_text())
            self.assertEqual(len(result['validation_overrides']),1)

    def test_current_map_appended_source_ids_include_real_art(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            inputs={
                'data/maps/source_map_runtime.json': {'maps':{'aden_world':{'gameplay_snapshot':'res://data/maps/current.json'}}},
                'data/maps/current.json': {'gameplay':{'monster_spawn':[]}},
                'data/combat_animation_profiles.json': {'profiles':{}},
                'data/monsters/source3_map_spawns.json': {'rows':[{'map_id':'aden_world','game_source_id':'source:1'},{'map_id':'another','game_source_id':'source:2'}]},
                'data/monsters/reviewed_source_monsters.json': {'records':[{'sourceId':'source:1','source_portrait':'res://assets/monsters/reviewed_source/current/portrait.png','animation_profile':{'frames_path':'res://assets/monsters/reviewed_source/current/frames.tres'}},{'sourceId':'source:2','source_portrait':'res://assets/unused.png'}]},
            }
            for path,value in inputs.items():
                p=root/path;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(value))
            scope=CORE.current_actor_scope(lambda p:(root/p).read_bytes(),lambda p:(root/p).is_file())
            self.assertEqual(scope['source_spawn_ids'],['source:1'])
            self.assertIn('assets/monsters/reviewed_source/current/portrait.png',scope['paths'])
            self.assertIn('assets/monsters/reviewed_source/current/frames.tres',scope['paths'])
            self.assertNotIn('assets/unused.png',scope['paths'])

    def test_current_map_roster_and_classes_import_without_inactive_actor_banks(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            live='assets/actors/eight_direction/current/SpriteFrames.tres'
            inactive='assets/actors/eight_direction/inactive/SpriteFrames.tres'
            records={
                'data/maps/source_map_runtime.json':{'maps':{'aden_world':{'gameplay_snapshot':'res://data/maps/current.json','grid_sha256':'current-grid','layout_revision':7}}},
                'data/maps/current.json':{'gameplay':{'monster_spawn':[{'monster_types':['Scout']}]}},
                'data/monsters/reviewed_source_monsters.json':{'records':[{'name':'Appended','source_portrait':'res://assets/monsters/reviewed_source/current-extra/portrait.png'}]},
                'data/monsters/source3_map_spawns.json':{'rows':[{'map_id':'aden_world','grid_sha256':'current-grid','layout_revision':7,'name':'Appended'}, {'map_id':'aden_world','grid_sha256':'old-grid','layout_revision':7,'name':'Inactive'}]},
                'data/monsters/local_source_habitats.json':{'rows':[{'map_id':'other-map','grid_sha256':'current-grid','layout_revision':7,'monster_types':['Inactive']}]},
                'data/combat_animation_profiles.json':{'profiles':{'class:0':{'frames_path':'res://'+live},'monster:Scout':{'frames_path':'res://'+live},'monster:Inactive':{'frames_path':'res://'+inactive}}},
            }
            for name,value in records.items():
                p=root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(value))
            extra=root/'assets/monsters/reviewed_source/current-extra/portrait.png'
            extra.parent.mkdir(parents=True,exist_ok=True);extra.write_bytes(b'immutable current appended population fixture')
            (root/'scripts/main.gd').write_text('const DATA="res://data/combat_animation_profiles.json"\nconst REVIEWED="res://data/monsters/reviewed_source_monsters.json"')
            for path in [live,inactive]:
                p=root/path;p.parent.mkdir(parents=True,exist_ok=True)
                image=str(p.parent.relative_to(root))+'/idle.png'
                p.write_text('[gd_resource type="SpriteFrames" format=3]\n[ext_resource type="Texture2D" path="res://'+image+'"]\n')
                (root/image).write_bytes(b'unchanged fixture pixels')
            result=CORE.stage(root,Path(temporary)/'stage')
            selected={row['path'] for row in result['files']}
            self.assertTrue({live,live.replace('SpriteFrames.tres','idle.png')} <= selected)
            self.assertNotIn(inactive,selected)
            self.assertEqual(result['current_actor_scope']['monster_names'],['Appended','Scout'])
            self.assertIn(str(extra.relative_to(root)),selected)
            self.assertIn(inactive,{row['path'] for row in result['deferred_actor_imports']})
            self.assertEqual((root/'data/combat_animation_profiles.json').read_bytes(),(Path(temporary)/'stage/data/combat_animation_profiles.json').read_bytes())

    def test_missing_scene_dependency_fails_before_staging(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            (root/'Main.tscn').write_text('[ext_resource path="res://assets/not-committed.png"]')
            with self.assertRaises(FileNotFoundError):CORE.stage(root,Path(temporary)/'stage')
            self.assertFalse((Path(temporary)/'stage').exists())

    def test_current_source_spawn_portraits_and_animation_are_in_scope(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            live='assets/monsters/reviewed_source/source-live/'
            inactive='assets/monsters/reviewed_source/source-stale/'
            records={
                'data/maps/source_map_runtime.json':{'maps':{'aden_world':{'gameplay_snapshot':'res://data/maps/current.json','grid_sha256':'pinned-grid','layout_revision':523}}},
                'data/maps/current.json':{'gameplay':{'monster_spawn':[]}},
                'data/monsters/source3_map_spawns.json':{'rows':[
                    {'map_id':'aden_world','grid_sha256':'pinned-grid','layout_revision':523,'name':'Live','game_source_id':'source-live'},
                    {'map_id':'aden_world','grid_sha256':'stale-grid','layout_revision':523,'name':'Stale','game_source_id':'source-stale'}]},
                'data/combat_animation_profiles.json':{'profiles':{}},
                'data/monsters/reviewed_source_monsters.json':{'records':[
                    {'name':'Live','sourceId':'source-live','source_portrait':'res://'+live+'portrait.png','animation_profile':{'frames_path':'res://'+live+'frames.tres'}},
                    {'name':'Stale','sourceId':'source-stale','source_portrait':'res://'+inactive+'portrait.png','animation_profile':{'frames_path':'res://'+inactive+'frames.tres'}}]},
            }
            for name,value in records.items():
                p=root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(value))
            for prefix in [live,inactive]:
                p=root/(prefix+'frames.tres');p.parent.mkdir(parents=True,exist_ok=True)
                p.write_text('[gd_resource type="SpriteFrames" format=3]\n[ext_resource type="Texture2D" path="res://'+prefix+'idle.png"]\n')
                for image in ['portrait.png','idle.png']:(root/(prefix+image)).write_bytes(b'unchanged fixture art')
            # Production code resolves these catalogs dynamically.
            (root/'scripts/main.gd').write_text('const SOURCES="res://data/monsters/reviewed_source_monsters.json"')
            result=CORE.stage(root,Path(temporary)/'stage')
            selected={row['path'] for row in result['files']}
            self.assertTrue({live+'portrait.png',live+'frames.tres',live+'idle.png'}<=selected)
            self.assertNotIn(inactive+'portrait.png',selected)
            self.assertEqual(result['current_actor_scope']['monster_names'],['Live'])

    def test_missing_shader_preload_fails_before_engine_import(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            for source in [
                    'const SHADER = preload("res://shaders/missing.gdshader")',
                    "const SHADER = preload('res://shaders/missing.gdshader')",
                    'const SHADER = preload(\n  "res://shaders/missing.gdshader"\n)',
                    "const SHADER = preload (\n  'res://shaders/missing.gdshader'\n)"]:
                with self.subTest(source=source):
                    (root/'scripts/main.gd').write_text(source)
                    with self.assertRaisesRegex(FileNotFoundError,'shaders/missing.gdshader'):
                        CORE.stage(root,Path(temporary)/'stage')
                    self.assertFalse((Path(temporary)/'stage').exists())

            for call in ['preload(', 'preload \n(\t', 'preload\u2003(\u0085', 'mypreload (']:
                with self.subTest(call=call):
                    (root/'scripts/main.gd').write_text('const SHADER = '+call+'"res://shaders/missing.gdshader")')
                    with self.assertRaisesRegex(FileNotFoundError,'shaders/missing.gdshader'):
                        CORE.stage(root,Path(temporary)/'stage')
                    self.assertFalse((Path(temporary)/'stage').exists())

    def test_preload_suffix_keeps_existing_unicode_and_boundary_semantics(self):
        prefixes = ['', 'x', 'preload(', 'preload () ', '\nprior = preload(\"ignored\")\n']
        suffixes = ['preload(', 'preload ( ', 'preload\n(\t', 'preload\u2003(\u0085',
                    'preload\x1c(\x1f', 'preload\u200b(', 'preloadx(', 'preload( x',
                    'preload(( ', 'preload( )', 'pre load(', 'PRELOAD(', 'load(', '']
        for prefix in prefixes:
            for suffix in suffixes:
                source = prefix + suffix + '"res://assets/missing.png"'
                end = source.index('"res://assets/missing.png"')
                expected = bool(re.search(r'preload\s*\(\s*$', source[:end]))
                with self.subTest(prefix=prefix, suffix=suffix):
                    self.assertEqual(CORE.is_preload_reference(source,end), expected)

    def test_optional_catalog_literals_stay_optional_after_prior_preload(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            catalog='{"note":"preload (", "missing":"res://assets/optional.png"}'
            (root/'data/live.json').write_text(catalog)
            result=CORE.stage(root,Path(temporary)/'stage')
            self.assertIn('assets/optional.png',result['guarded_or_dynamic_literals'])
            self.assertEqual((Path(temporary)/'stage/data/live.json').read_text(),catalog)

    def test_escape_and_existing_project_are_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)/'repo';root.mkdir();self.fixture(root)
            (root/'scripts/main.gd').write_text('const BAD = "res://assets/../../other.png"')
            with self.assertRaises(ValueError):CORE.stage(root,Path(temporary)/'stage')
            existing=Path(temporary)/'existing';existing.mkdir();(existing/'save.json').write_text('keep')
            with self.assertRaises(ValueError):CORE.stage(root,existing)
            self.assertEqual((existing/'save.json').read_text(),'keep')

    def test_spine_mesh_suites_are_staged_and_run_with_exact_completion_markers(self):
        expected = {
            'character_spine_mesh_player_test': 'CHARACTER_SPINE_MESH_PLAYER_RESULT',
            'character_spine_mesh_factory_test': 'CHARACTER_SPINE_MESH_FACTORY_RESULT',
        }
        names = [name for name, _ in CORE.CHECKS]
        for name, marker in expected.items():
            with self.subTest(name=name):
                self.assertEqual(names.count(name), 1)
                self.assertEqual(dict(CORE.CHECKS)[name], [])
                source = (Path(__file__).parent / (name + '.gd')).read_text()
                self.assertIn('print("' + marker + ' "', source)
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / 'repo'
            root.mkdir()
            self.fixture(root)
            with contextlib.redirect_stdout(io.StringIO()):
                staged = CORE.stage(root, Path(temporary) / 'stage')
            paths = {row['path'] for row in staged['files']}
            for name in expected:
                self.assertIn('tests/' + name + '.gd', paths)
            arguments = ['ci_core.py', '--root', str(root), '--stage', str(Path(temporary) / 'mock-stage'),
                         '--godot', 'unused-mocked-godot', '--logs', str(Path(temporary) / 'logs')]
            # Exercise the real launcher's marker map and command construction;
            # no engine or complete core gate runs in this Python regression.
            with mock.patch.object(sys, 'argv', arguments), \
                 mock.patch.object(CORE, 'stage', return_value={'files': []}), \
                 mock.patch.object(CORE, 'run') as launch, \
                 mock.patch.dict(os.environ, {'TWILIGHT_SOURCE_MAP_PACK': str(Path(temporary) / 'unused-pack')}), \
                 contextlib.redirect_stdout(io.StringIO()):
                CORE.main()
            calls = {call.args[0][-1]: call for call in launch.call_args_list if '--script' in call.args[0]}
            for name, marker in expected.items():
                with self.subTest(name=name):
                    call = calls['res://tests/' + name + '.gd']
                    self.assertEqual(call.args[0][:2], ['unused-mocked-godot', '--headless'])
                    self.assertEqual(call.args[5], marker)
                    self.assertEqual(call.args[4], 180)

    def test_pride_faith_tower_main_route_is_registered_once_with_its_marker(self):
        # User 2026-12-08: the 오만과 신념의 탑 village -> 1층 -> 귀환 route runs
        # on actual Main with the original pack (SKIPPED, never passed, without).
        name, marker = 'pride_faith_tower_main_test', 'PRIDE_FAITH_TOWER_RESULT'
        names = [check for check, _ in CORE.CHECKS]
        self.assertEqual(names.count(name), 1)
        self.assertEqual(dict(CORE.CHECKS)[name], [])
        self.assertIn(name, CORE.ISOLATED_CHECKS)
        source = (Path(__file__).parent / (name + '.gd')).read_text()
        self.assertIn('print("' + marker + ' "', source)
        self.assertIn('"skipped": skipped', source)
        self.assertIn('res://tests/qa_class_selection.gd', source)
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / 'repo'
            root.mkdir()
            self.fixture(root)
            with contextlib.redirect_stdout(io.StringIO()):
                staged = CORE.stage(root, Path(temporary) / 'stage')
            paths = {row['path'] for row in staged['files']}
            self.assertIn('tests/' + name + '.gd', paths)
            self.assertIn('tests/qa_class_selection.gd', paths)
            arguments = ['ci_core.py', '--root', str(root), '--stage', str(Path(temporary) / 'mock-stage'),
                         '--godot', 'unused-mocked-godot', '--logs', str(Path(temporary) / 'logs')]
            with mock.patch.object(sys, 'argv', arguments), \
                 mock.patch.object(CORE, 'stage', return_value={'files': []}), \
                 mock.patch.object(CORE, 'run') as launch, \
                 mock.patch.dict(os.environ, {'TWILIGHT_SOURCE_MAP_PACK': str(Path(temporary) / 'unused-pack')}), \
                 contextlib.redirect_stdout(io.StringIO()):
                CORE.main()
            calls = {call.args[0][-1]: call for call in launch.call_args_list if '--script' in call.args[0]}
            call = calls['res://tests/' + name + '.gd']
            self.assertEqual(call.args[0][:2], ['unused-mocked-godot', '--headless'])
            self.assertEqual(call.args[5], marker)

    def test_spine_mesh_completion_markers_reject_silent_or_failed_runs(self):
        for marker in ['CHARACTER_SPINE_MESH_PLAYER_RESULT', 'CHARACTER_SPINE_MESH_FACTORY_RESULT']:
            with tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                good = marker + ' ' + json.dumps({'checks': 1, 'failures': []})
                CORE.run([sys.executable, '-c', 'print(' + repr(good) + ')'],
                         root, root / 'positive.txt', os.environ.copy(), 5, marker)
                for output in [
                    'exited without running the suite',
                    marker + '_OTHER ' + json.dumps({'checks': 1, 'failures': []}),
                    marker + ' ' + json.dumps({'checks': 1, 'failures': ['controlled failed assertion']}),
                    good + '\nERROR: controlled engine failure after completion',
                ]:
                    with self.subTest(marker=marker, output=output), contextlib.redirect_stdout(io.StringIO()):
                        with self.assertRaises(RuntimeError):
                            CORE.run([sys.executable, '-c', 'print(' + repr(output) + ')'],
                                     root, root / 'negative.txt', os.environ.copy(), 5, marker)

    def test_zero_exit_without_completion_or_with_engine_error_fails(self):
        with tempfile.TemporaryDirectory() as temporary:
            root=Path(temporary)
            for output in ['ERROR: controlled negative fixture', 'exited without running the test']:
                with self.subTest(output=output), contextlib.redirect_stdout(io.StringIO()):
                    with self.assertRaises(RuntimeError):
                        CORE.run([sys.executable,'-c','print('+repr(output)+')'],root,root/'log.txt',os.environ.copy(),5,'DONE')

class CoreSkipAccountingTest(unittest.TestCase):
    """A check that ran only its pack-free part is SKIPPED, never a pass."""
    MARKER = 'X_RESULT'

    def outcome(self, output):
        with tempfile.TemporaryDirectory() as temporary, contextlib.redirect_stdout(io.StringIO()):
            root = Path(temporary)
            return CORE.run([sys.executable, '-c', 'print(' + repr(output) + ')'],
                            root, root / 'log.txt', os.environ.copy(), 5, self.MARKER)

    def test_full_run_passes(self):
        self.assertEqual(self.outcome(self.MARKER + ' ' + json.dumps({'checks': 3, 'failures': []})),
                         {'status': 'passed', 'reason': ''})

    def test_marker_flag_and_skip_line_are_skipped_with_reason(self):
        flagged = self.MARKER + ' ' + json.dumps({'checks': 0, 'failures': [], 'skipped': True, 'skip_reason': 'needs --source523-pack'})
        self.assertEqual(self.outcome(flagged), {'status': 'skipped', 'reason': 'needs --source523-pack'})
        legacy = 'X SKIPPED: run with --source523-pack=<root>\n' + self.MARKER + ' ' + json.dumps({'checks': 0, 'failures': [], 'skipped': True})
        self.assertEqual(self.outcome(legacy), {'status': 'skipped', 'reason': 'run with --source523-pack=<root>'})
        result_field = self.MARKER + ' ' + json.dumps({'result': 'SKIPPED', 'failures': []})
        self.assertEqual(self.outcome(result_field)['status'], 'skipped')

    def test_failures_still_fail_before_any_skip(self):
        for output in [self.MARKER + ' ' + json.dumps({'failures': ['x'], 'skipped': True}),
                       'X SKIPPED: no pack\nERROR: controlled engine failure']:
            with self.subTest(output=output), contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(RuntimeError):
                    self.outcome(output)

    def test_report_lists_every_skip(self):
        with tempfile.TemporaryDirectory() as temporary:
            summary = Path(temporary) / 'summary.md'
            out = io.StringIO()
            with mock.patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': str(summary)}), contextlib.redirect_stdout(out):
                CORE.report_skipped([['b_test', 'needs pack'], ['a_test', 'needs GL']], 10)
            text = out.getvalue()
            self.assertIn('CORE_SKIPPED_RESULT', text)
            self.assertIn('2 of 10 checks skipped', text)
            table = summary.read_text()
            self.assertIn('| a_test | needs GL |', table)
            self.assertIn('| b_test | needs pack |', table)

class CoreShardTest(unittest.TestCase):
    SHARDS, LANES = 5, 3

    def plan(self):
        return CORE.plan_shards(CORE.CHECKS, self.SHARDS, self.LANES, CORE.load_shard_weights())

    def test_real_plan_covers_every_check_exactly_once_and_is_deterministic(self):
        plan = self.plan()
        coverage = CORE.verify_plan(CORE.CHECKS, plan)
        self.assertEqual((coverage['planned'], coverage['missing'], coverage['duplicated']),
                         (len(CORE.CHECKS), 0, 0))
        self.assertEqual(plan, self.plan())
        self.assertEqual(coverage['digest'], CORE.plan_digest(CORE.CHECKS, self.plan()))

    def test_shared_profile_lane_keeps_the_leading_shared_order(self):
        plan = self.plan()
        parallel = CORE.ISOLATED_CHECKS | CORE.PARALLEL_FIXTURE_CHECKS
        shared = [i for i, (name, _) in enumerate(CORE.CHECKS) if name not in parallel]
        lane = [entry[0] for entry in plan[0][0]['checks']]
        self.assertTrue(plan[0][0]['shared_profile'])
        self.assertEqual(lane, shared[:len(lane)])
        others = [l for s in plan for l in s if l is not plan[0][0]]
        self.assertFalse(any(l['shared_profile'] for l in others))
        for l in others:
            indexes = [entry[0] for entry in l['checks']]
            self.assertEqual(indexes, sorted(indexes))

    def test_timing_budget_checks_run_alone_in_one_extra_lane(self):
        plan = self.plan()
        self.assertEqual(len(plan), self.SHARDS + 1)
        solo = plan[-1]
        self.assertEqual(len(solo), 1)
        self.assertTrue(solo[0]['solo'])
        self.assertFalse(solo[0]['shared_profile'])
        self.assertEqual(sorted({entry[1] for entry in solo[0]['checks']}), sorted(CORE.SOLO_TIMING_CHECKS))
        self.assertTrue(CORE.SOLO_TIMING_CHECKS <= {name for name, _ in CORE.CHECKS})
        # The known race under repair (#1361) is neither skipped nor moved.
        self.assertNotIn('sp2_background_load_test', CORE.SOLO_TIMING_CHECKS)
        self.assertNotIn('sp2_background_load_test', {e[1] for e in solo[0]['checks']})
        for shard in plan[:-1]:
            for lane in shard:
                self.assertFalse({entry[1] for entry in lane['checks']} & CORE.SOLO_TIMING_CHECKS)

    def test_solo_shard_keeps_the_same_shared_profile_prefix(self):
        weights = CORE.load_shard_weights()
        with_solo = self.plan()
        without = CORE.plan_shards(CORE.CHECKS, self.SHARDS, self.LANES, weights, solo=frozenset())
        self.assertEqual(with_solo[0][0]['checks'], without[0][0]['checks'])

    def test_misplaced_timing_check_is_rejected(self):
        plan = self.plan()
        moved = plan[-1][0]['checks'].pop()
        plan[1][1]['checks'].append(moved)
        with self.assertRaises(ValueError):
            CORE.verify_plan(CORE.CHECKS, plan)
        with self.assertRaises(ValueError):
            CORE.verify_plan(CORE.CHECKS, self.plan(), solo=frozenset({'no_such_timing_test'}))

    def test_tampered_plan_with_lost_or_duplicated_check_is_rejected(self):
        lost = self.plan()
        lost[1][1]['checks'].pop()
        doubled = self.plan()
        doubled[2][0]['checks'].append(list(doubled[3][0]['checks'][0]))
        renamed = self.plan()
        renamed[4][2]['checks'][0][1] = 'not_a_real_check'
        for plan in (lost, doubled, renamed):
            with self.assertRaises(ValueError):
                CORE.verify_plan(CORE.CHECKS, plan)

    def receipts(self, directory, plan, mutate=None):
        digest = CORE.plan_digest(CORE.CHECKS, plan)
        for shard, lanes in enumerate(plan):
            receipt = {'shard': shard, 'shards': len(plan), 'plan_digest': digest, 'failures': [],
                       'completed': sorted(entry for lane in lanes for entry in lane['checks'])}
            if mutate:
                receipt = mutate(shard, receipt)
            if receipt is None:
                continue
            path = Path(directory) / ('core-transition-x-shard-%d' % shard)
            path.mkdir()
            (path / CORE.SHARD_RESULT).write_text(json.dumps(receipt))

    def test_aggregate_accepts_only_complete_successful_shards(self):
        plan = self.plan()
        with tempfile.TemporaryDirectory() as directory:
            self.receipts(directory, plan)
            result = CORE.verify_shard_results(CORE.CHECKS, plan, Path(directory))
            self.assertEqual(result['failures'], [])
            self.assertEqual(result['completed'], len(CORE.CHECKS))
            self.assertEqual(result['skipped'], 0)
            self.assertEqual(result['passed'], len(CORE.CHECKS))
        with tempfile.TemporaryDirectory() as directory:
            self.receipts(directory, plan, lambda s, r: dict(r, skipped=[[r['completed'][0][1], 'needs pack']]) if s == 0 and r['completed'] else r)
            result = CORE.verify_shard_results(CORE.CHECKS, plan, Path(directory))
            self.assertEqual(result['failures'], [])
            self.assertEqual(result['skipped'], 1)
            self.assertEqual(result['passed'], len(CORE.CHECKS) - 1)
            self.assertEqual(result['skipped_checks'][0][1], 'needs pack')
        cases = {
            'missing shard': lambda s, r: None if s == 3 else r,
            'failed shard': lambda s, r: dict(r, failures=['x_test.txt: exit=1']) if s == 1 else r,
            'dropped check': lambda s, r: dict(r, completed=r['completed'][1:]) if s == 2 else r,
            'other plan': lambda s, r: dict(r, plan_digest='0' * 64) if s == 0 else r,
            'duplicated check': lambda s, r: dict(r, completed=r['completed'] + r['completed'][:1]) if s == 4 else r,
        }
        for label, mutate in cases.items():
            with self.subTest(label), tempfile.TemporaryDirectory() as directory:
                self.receipts(directory, plan, mutate)
                self.assertNotEqual(CORE.verify_shard_results(CORE.CHECKS, plan, Path(directory))['failures'], [])

    PACK_WEIGHTS = Path(__file__).parents[1] / 'tools/ci_source523_pack_weights.json'

    def test_pack_weights_only_rebalance_the_fresh_profile_checks(self):
        core = CORE.plan_shards(CORE.CHECKS, 8, 2, CORE.load_shard_weights())
        checks, plan, coverage = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS)
        self.assertEqual((checks, coverage['planned']), (CORE.CHECKS, len(CORE.CHECKS)))
        # No check changes its profile conditions or leaves the timing shard.
        self.assertEqual(plan[0][0], core[0][0])
        self.assertEqual(plan[-1], core[-1])
        weights = CORE.load_shard_weights(self.PACK_WEIGHTS)
        self.assertFalse(set(weights) - CORE.pack_check_names())
        default = CORE.unmeasured_seconds(weights)
        loads = [sum(weights.get(entry[1], default) for entry in lane['checks'])
                 for shard in plan[:-1] for lane in shard if not lane['shared_profile']]
        self.assertLess(max(loads), 1.1 * min(loads))

    def test_core_gate_plan_is_the_full_plan(self):
        for shards, lanes in ((5, 3), (8, 2)):
            checks, plan, _ = CORE.core_plan(CORE.CHECKS, shards, lanes)
            self.assertIs(checks, CORE.CHECKS)
            self.assertEqual(plan, CORE.plan_shards(CORE.CHECKS, shards, lanes, CORE.load_shard_weights()))

    def test_partial_run_covers_exactly_the_named_checks(self):
        full = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS)[1]
        shared = full[0][0]['checks'][0][1]
        solo = sorted(CORE.SOLO_TIMING_CHECKS)[0]
        fresh = full[3][1]['checks'][0][1]
        names = CORE.parse_check_names(f'tests/{fresh}.gd, {solo}\n{shared} {fresh}')
        self.assertEqual(names, [fresh, solo, shared])
        checks, plan, coverage = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS, names)
        self.assertEqual(checks, [check for check in CORE.CHECKS if check[0] in names])
        self.assertEqual((coverage['planned'], coverage['missing'], len(plan)), (len(checks), 0, 2))
        # Each check keeps the profile and the timing shard of the full run.
        self.assertEqual({entry[1] for entry in plan[0][0]['checks']}, {shared})
        self.assertEqual({entry[1] for entry in plan[0][1]['checks']}, {fresh})
        self.assertEqual({entry[1] for entry in plan[-1][0]['checks']}, {solo})
        # A partial receipt never passes as the full run.
        with tempfile.TemporaryDirectory() as directory:
            for shard, lanes in enumerate(plan):
                path = Path(directory) / str(shard)
                path.mkdir()
                (path / CORE.SHARD_RESULT).write_text(json.dumps({'shard': shard, 'plan_digest': coverage['digest'], 'failures': [],
                    'completed': [entry for lane in lanes for entry in lane['checks']]}))
            self.assertEqual(CORE.verify_shard_results(checks, plan, Path(directory))['failures'], [])
            self.assertNotEqual(CORE.verify_shard_results(CORE.CHECKS, full, Path(directory))['failures'], [])

    def test_unmeasured_pack_checks_count_as_a_main_check(self):
        weights = CORE.load_shard_weights(self.PACK_WEIGHTS)
        self.assertGreaterEqual(CORE.unmeasured_seconds(weights), 40)
        # The required gate keeps the median of its own file.
        core = CORE.load_shard_weights()
        self.assertEqual(CORE.unmeasured_seconds(core), sorted(core.values())[len(core) // 2])

    def test_partial_run_is_split_by_its_fresh_profile_checks(self):
        weights = CORE.load_shard_weights(self.PACK_WEIGHTS)
        shared = {entry[1] for entry in CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS)[1][0][0]['checks']}
        fresh = [n for n in dict.fromkeys(name for name, _ in CORE.CHECKS) if n not in shared | CORE.SOLO_TIMING_CHECKS]
        slow = sorted(fresh, key=lambda n: -weights.get(n, CORE.unmeasured_seconds(weights)))[5:80]
        for names in (slow, slow[:3], slow[:1], sorted(shared)[:4] + slow):
            with self.subTest(count=len(names)):
                checks, plan, _ = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS, names)
                minutes = [sum(weights.get(entry[1], CORE.unmeasured_seconds(weights)) for entry in lane['checks']) / 60
                           for shard in plan for lane in shard]
                # Far below the workflow's 120 minutes, and small runs stay one shard.
                self.assertLess(max(minutes), 45)
                self.assertEqual(len(plan) == 1, len(names) < 5)

    def test_fresh_profiles_leave_no_shared_lane(self):
        for only in ((), [CORE.CHECKS[i][0] for i in (0, 40, 41, 300)]):
            with self.subTest(only=only):
                checks, plan, coverage = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS, only, fresh=True)
                self.assertEqual((coverage['planned'], coverage['missing'], coverage['duplicated']), (len(checks), 0, 0))
                self.assertFalse(any(lane['shared_profile'] for shard in plan for lane in shard))
                with self.assertRaises(ValueError):
                    CORE.verify_plan(checks, plan, CORE.SOLO_TIMING_CHECKS & {name for name, _ in checks})
        weights = CORE.load_shard_weights(self.PACK_WEIGHTS)
        plan = CORE.core_plan(CORE.CHECKS, 8, 2, self.PACK_WEIGHTS, fresh=True)[1]
        loads = [sum(weights.get(entry[1], CORE.unmeasured_seconds(weights)) for entry in lane['checks'])
                 for shard in plan[:-1] for lane in shard]
        self.assertLess(max(loads), 1.1 * min(loads))
        # The timing checks still run alone, and the required gate keeps its shared lane.
        self.assertEqual(plan[-1], CORE.core_plan(CORE.CHECKS, 8, 2)[1][-1])
        self.assertTrue(CORE.core_plan(CORE.CHECKS, 5, 3)[1][0][0]['shared_profile'])
        core = (Path(__file__).parents[1] / '.github/workflows/core-transition-validate.yml').read_text()
        self.assertNotIn('--fresh-profiles', core)

    # Files the prepared profile holds, or a first start on a new device.
    COLD_WORDS = re.compile(r'current523_bake|startup_seed|verified_stamps|source_rules|sp2_manifest|growth96_definitions|original_ui_pages'
                            r'|title523/|bake_cache|prebake|fresh[ _-](install|profile|device)|first (boot|launch|start)', re.I)

    def test_checks_of_the_prepared_files_start_from_an_empty_profile(self):
        cold = CORE.load_cold_checks()
        self.assertTrue(CORE.SOLO_TIMING_CHECKS <= cold)
        root = Path(__file__).parents[1]
        missing = sorted(name for name in CORE.pack_check_names() - cold
                         if self.COLD_WORDS.search((root / 'tests' / (name + '.gd')).read_text(encoding='utf-8', errors='replace')))
        self.assertEqual(missing, [], 'add these to tools/ci_source523_cold_checks.json (with their reason group)')

    def test_prepared_profile_reaches_only_the_other_checks(self):
        cold = sorted(CORE.load_cold_checks())[0]
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'prepared'
            (source / 'current523_bake').mkdir(parents=True)
            (source / 'current523_bake/table.bin').write_bytes(b'built')
            with mock.patch.dict(CORE.PREPARED_PROFILE, {'source': source, 'home': Path('godot/app_userdata/Game'), 'cold': {cold}, 'copies': []}, clear=True):
                for name in ('warm_test', cold):
                    CORE.fill_profile(name, Path(directory) / name)
                copy = Path(directory) / 'warm_test/godot/app_userdata/Game/current523_bake/table.bin'
                self.assertEqual(copy.read_bytes(), b'built')
                # A check that damages its copy cannot reach the next one.
                copy.write_bytes(b'damaged')
                self.assertEqual((source / 'current523_bake/table.bin').read_bytes(), b'built')
                self.assertFalse((Path(directory) / cold).exists())
            CORE.fill_profile('warm_test', Path(directory) / 'none')
            self.assertFalse((Path(directory) / 'none').exists())

    def test_checks_of_both_profiles_run_twice_in_the_pack_run_only(self):
        both = CORE.load_both_checks()
        self.assertTrue(both)
        checks = CORE.with_empty_profile_entries(CORE.CHECKS)
        added = checks[len(CORE.CHECKS):]
        self.assertEqual(checks[:len(CORE.CHECKS)], CORE.CHECKS)
        self.assertEqual({name for name, _ in added}, both)
        self.assertTrue(all(args[-1] == CORE.EMPTY_PROFILE for _, args in added))
        self.assertFalse(any(CORE.EMPTY_PROFILE in args for _, args in CORE.CHECKS))
        for only in ((), sorted(both)[:2]):
            chosen, plan, coverage = CORE.core_plan(checks, 8, 2, self.PACK_WEIGHTS, only, fresh=True)
            entries = [entry for shard in plan for lane in shard for entry in lane['checks']]
            self.assertEqual((len(entries), coverage['missing'], coverage['duplicated']), (len(chosen), 0, 0))
            for name in only or both:
                states = [CORE.EMPTY_PROFILE in args for _, found, args in entries if found == name]
                self.assertEqual((states.count(True), states.count(False) >= 1), (1, True), name)
        # Each entry writes its own log, and only the marked one starts empty.
        name = sorted(both)[0]
        self.assertNotEqual(CORE.check_log_name(name, [CORE.EMPTY_PROFILE]), CORE.check_log_name(name, []))
        cold = CORE.load_cold_checks()
        self.assertTrue(CORE.starts_empty(name, [CORE.EMPTY_PROFILE], cold))
        self.assertFalse(CORE.starts_empty(name, [], cold))
        # The required gate runs each once: its workflow never asks for fresh profiles.
        self.assertIs(CORE.core_plan(CORE.CHECKS, 5, 3)[0], CORE.CHECKS)

    def test_pack_only_checks_run_in_the_pack_run_and_never_in_the_required_gate(self):
        root = Path(__file__).parents[1]
        markers = CORE.load_pack_only_checks()
        self.assertTrue(markers)
        self.assertFalse(set(markers) & {name for name, _ in CORE.CHECKS})
        for name, marker in markers.items():
            source = (root / 'tests' / (name + '.gd')).read_text(encoding='utf-8')
            parent = re.search(r'^extends "res://(tests/[^"]+)"', source, re.M)
            while marker not in source and parent:
                source = (root / parent[1]).read_text(encoding='utf-8')
                parent = re.search(r'^extends "res://(tests/[^"]+)"', source, re.M)
            self.assertIn(marker, source, name)
        checks = CORE.pack_run_checks()
        self.assertEqual(checks[:len(CORE.CHECKS)], CORE.CHECKS)
        _, plan, coverage = CORE.core_plan(checks, 8, 2, self.PACK_WEIGHTS, fresh=True)
        planned = [name for shard in plan for lane in shard for _, name, _ in lane['checks']]
        self.assertEqual({planned.count(name) for name in markers}, {1})
        self.assertEqual(coverage['planned'], len(checks))
        # The required gate asks for no fresh profiles, so it plans CHECKS alone.
        gate = [name for shard in CORE.core_plan(CORE.CHECKS, 5, 3)[1] for lane in shard for _, name, _ in lane['checks']]
        self.assertFalse(set(gate) & set(markers))

    def test_pack_only_list_rejects_core_checks_and_missing_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'c.json'
            for name, entry in ((CORE.CHECKS[0][0], {'marker': 'X_RESULT', 'reason': 'x'}),
                                ('new_test', {'reason': 'x'}), ('new_test', {'marker': 'X_RESULT'})):
                path.write_text(json.dumps({'checks': {name: entry}}))
                with self.subTest(name=name, entry=entry), self.assertRaises(ValueError):
                    CORE.load_pack_only_checks(path)

    def test_an_empty_profile_entry_gets_no_prepared_tables(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'prepared'
            (source / 'current523_bake').mkdir(parents=True)
            seen = {}
            def record(command, target, log, env, timeout, marker=''):
                seen[log.stem] = (Path(env['XDG_DATA_HOME']) / 'godot/app_userdata/Game/current523_bake').is_dir()
                return {}
            with mock.patch.dict(CORE.PREPARED_PROFILE, {'source': source, 'home': Path('godot/app_userdata/Game'), 'cold': set(), 'copies': []}, clear=True), \
                 mock.patch.object(CORE, 'run', record):
                for log, args in (('prepared', []), ('empty', [CORE.EMPTY_PROFILE])):
                    CORE.run_check('both_test', [], Path(directory), Path(directory) / (log + '.txt'), {}, '', isolate_profile=True, profile_args=args)
            self.assertEqual(seen, {'prepared': True, 'empty': False})

    def test_both_profiles_reject_a_check_that_always_starts_empty(self):
        data = json.loads(CORE.COLD_CHECKS.read_text())
        for wrong in (sorted(CORE.load_cold_checks())[0], 'no_such_test'):
            with self.subTest(wrong), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / 'cold.json'
                path.write_text(json.dumps({**data, 'both': {'reason': 'x', 'checks': [wrong]}}))
                with self.assertRaises(ValueError):
                    CORE.load_both_checks(path)

    def test_the_timing_shard_needs_no_prepared_tables(self):
        # Every check of the solo shard starts empty, so main() skips its preparing boot.
        checks = CORE.with_empty_profile_entries(CORE.CHECKS)
        plan = CORE.core_plan(checks, 8, 2, self.PACK_WEIGHTS, fresh=True)[1]
        cold = CORE.load_cold_checks()
        empty = [all(CORE.starts_empty(name, args, cold) for lane in shard for _, name, args in lane['checks']) for shard in plan]
        self.assertEqual(empty, [False] * 8 + [True])

    def test_an_unfinished_preparing_boot_is_not_used(self):
        script = "import pathlib,os,sys;p=pathlib.Path(os.environ['XDG_DATA_HOME'],'godot/app_userdata/Game/current523_bake');p.mkdir(parents=True);print('SCRIPT ERROR: x' if sys.argv[1]=='error' else 'BOOT', flush=True)"
        for mode in ('error', 'exit'):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()) as output:
                self.assertFalse(CORE.prepare_profile([sys.executable, '-c', script, mode], directory, Path(directory), Path(directory) / 'log.txt', dict(os.environ), limit=10))
                self.assertIn('every check starts empty', output.getvalue())
                self.assertEqual(CORE.PREPARED_PROFILE, {})

    def test_the_preparing_boot_keeps_tables_only_from_an_unchanged_pack(self):
        script = """import os, pathlib, sys, time
home = pathlib.Path(os.environ['XDG_DATA_HOME'], 'godot/app_userdata/Game')
(home / 'current523_bake').mkdir(parents=True)
(home / 'current523_bake/table.bin').write_bytes(b'built')
(home / 'twilight_v20_save.json').write_text('{}')
(home / 'growth96_definitions').mkdir()
(home / 'growth96_definitions/source.zip').symlink_to(sys.argv[2])
if sys.argv[1] == 'writes_pack': (home / 'growth96_definitions/source.zip').write_bytes(b'fake')
print('BOOT_PROGRESS ev=loading_ready stage=-', flush=True)
time.sleep(60)
"""
        for mode, used in (('clean', True), ('writes_pack', False)):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()), \
                    mock.patch.dict(CORE.PREPARED_PROFILE, {}, clear=True):
                root = self.pack(directory)
                guard = CORE.PackGuard(root, Path(directory) / 'keep')
                failures = []
                command = [sys.executable, '-c', script, mode, str(root / 'tables/source.zip')]
                self.assertEqual(CORE.prepare_profile(command, directory, Path(directory), Path(directory) / 'log.txt', dict(os.environ), guard, failures, limit=30, quiet=1), used)
                self.assertEqual((root / 'tables/source.zip').read_bytes(), b'original tables')
                if used:
                    # Tables only: no save, no link to the pack.
                    self.assertEqual([path.name for path in CORE.PREPARED_PROFILE['source'].iterdir()], ['current523_bake'])
                    self.assertEqual(failures, [])
                else:
                    self.assertEqual(CORE.PREPARED_PROFILE, {})
                    self.assertIn('prepared profile boot', failures[0])

    def pack(self, directory) -> Path:
        root = Path(directory) / 'pack'
        (root / 'tables').mkdir(parents=True)
        (root / 'bank/actors').mkdir(parents=True)
        (root / 'tables/source.zip').write_bytes(b'original tables')
        (root / 'bank/manifest.json').write_text('{}')
        (root / 'bank/actors/action-1.json').write_text('[]')
        (Path(directory) / 'keep').mkdir()
        return root

    def test_a_check_that_writes_the_pack_through_a_link_fails_by_name(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()) as output:
            root = self.pack(directory)
            guard = CORE.PackGuard(root, Path(directory) / 'keep')
            guard.begin('clean_test')
            guard.end('clean_test')
            # The game's own link into the profile, as source523_pack.gd makes it.
            link = Path(directory) / 'source.zip'
            link.symlink_to(root / 'tables/source.zip')
            guard.begin('other_lane_test')
            guard.begin('writes_test')
            link.write_bytes(b'fake')
            with self.assertRaisesRegex(RuntimeError, r"tables/source.zip.*other_lane_test.*writes_test"):
                guard.end('writes_test')
            self.assertIn('CORE_PACK_CHANGED', output.getvalue())
            # Later checks read the original again, and nobody else is blamed.
            self.assertEqual(link.read_bytes(), b'original tables')
            guard.end('other_lane_test')
            guard.finish()

    def test_other_pack_files_are_compared_at_the_end(self):
        changes = {'changed': lambda root: (root / 'bank/actors/action-1.json').write_text('[1]'),
                   'removed': lambda root: (root / 'bank/actors/action-1.json').unlink(),
                   'added': lambda root: (root / 'bank/actors/new.json').write_text('x')}
        for label, change in changes.items():
            with self.subTest(label), tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
                root = self.pack(directory)
                guard = CORE.PackGuard(root, Path(directory) / 'keep')
                guard.begin('a_test')
                change(root)
                guard.end('a_test')
                with self.assertRaisesRegex(RuntimeError, 'bank/actors'):
                    guard.finish()

    def test_same_size_and_time_is_found_by_its_bytes(self):
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            root = self.pack(directory)
            guard = CORE.PackGuard(root, Path(directory) / 'keep')
            path = root / 'tables/source.zip'
            before = path.stat().st_mtime_ns
            path.write_bytes(b'modified tables')
            os.utime(path, ns=(before, before))
            with self.assertRaisesRegex(RuntimeError, 'tables/source.zip'):
                guard.finish()
            self.assertEqual(path.read_bytes(), b'original tables')

    def test_pack_is_read_only_before_any_check(self):
        text = (Path(__file__).parents[1] / '.github/workflows/core-source523-pack.yml').read_text()
        lock = text.index('chmod -R a-w "$RUNNER_TEMP/source523"')
        self.assertLess(text.index('python3 tools/ci_source523_pack.py --zips'), lock)
        self.assertLess(lock, text.index('--pack-check-config'))
        self.assertEqual(CORE.pack_root(['--x', '--source523-pack=/p/a']), Path('/p/a'))
        self.assertIsNone(CORE.pack_root(['--x']))

    def test_partial_run_rejects_unknown_and_empty_names(self):
        for names in ([], ['no_such_test'], [CORE.CHECKS[0][0], 'no_such_test'], [CORE.CHECKS[0][0]] * 2):
            with self.subTest(names=names), self.assertRaises(ValueError):
                CORE.select_checks(CORE.CHECKS, names)
        for text in ('no_such_test', ' , '):
            with self.subTest(text=text), mock.patch('sys.argv', ['ci_core.py', '--shards', '8', '--shard-lanes', '2', '--plan-only', '--only', text]):
                with self.assertRaises(ValueError):
                    CORE.main()

    def test_pack_workflow_runs_no_shard_on_pull_requests_and_marks_partial_runs(self):
        text = (Path(__file__).parents[1] / '.github/workflows/core-source523-pack.yml').read_text()
        paths = text.split('  pull_request:', 1)[1].split('permissions:', 1)[0]
        self.assertNotIn('- tools/ci_source523_pack_checks.json', paths)
        jobs = {name: body for name, body in re.findall(r'^  (gate|plan|shard|result):\n(.*?)(?=^  \w+:\n|\Z)', text.split('\njobs:\n', 1)[1], re.M | re.S)}
        self.assertEqual(sorted(jobs), ['gate', 'plan', 'result', 'shard'])
        for name in ('shard', 'result'):
            condition = re.search(r'^    if: (.*)$', jobs[name], re.M).group(1)
            self.assertIn("github.event_name != 'pull_request'", condition)
        for name, body in jobs.items():
            self.assertRegex(re.search(r'^    name: (.*)$', body, re.M).group(1), r"inputs\.checks && 'Partial pack .*일부", name)
        # The input reaches the shell through the environment only.
        self.assertNotIn('inputs.checks', re.sub(r'^(run-name|    name|  group|  PARTIAL_CHECKS):.*$', '', text.split('\nenv:\n', 1)[1], flags=re.M))
        self.assertEqual(text.count('--only "$PARTIAL_CHECKS"'), 3)
        self.assertEqual(text.count('--weights "$CORE_WEIGHTS"'), 3)
        # Plan, shards and the final count must agree on the profiles.
        self.assertEqual(text.count('--fresh-profiles'), 3)

    def test_only_a_full_run_by_hand_takes_eight_runners(self):
        text = (Path(__file__).parents[1] / '.github/workflows/core-source523-pack.yml').read_text()
        self.assertEqual(re.findall(r'^      max-parallel: (.*)$', text, re.M), ['${{ fromJSON(needs.plan.outputs.at_once) }}'])
        self.assertIn('      at_once: ${{ steps.at_once.outputs.count }}\n', text)
        script = textwrap.dedent(re.search(r'^        id: at_once\n.*?^        run: \|\n(.*?)(?=^      - )', text, re.M | re.S).group(1))
        for event, checks, count in (('workflow_dispatch', '', 8), ('workflow_dispatch', 'a_test', 4), ('schedule', '', 4), ('pull_request', '', 4)):
            with self.subTest(event=event, checks=checks), tempfile.NamedTemporaryFile('r') as output:
                subprocess.run(['bash', '-euc', script], check=True, stdout=subprocess.DEVNULL,
                               env={'PATH': os.environ['PATH'], 'EVENT': event, 'PARTIAL_CHECKS': checks, 'GITHUB_OUTPUT': output.name})
                self.assertEqual(output.read(), f'count={count}\n')

    def test_shard_lane_failure_stops_and_raises(self):
        lanes = [{'shared_profile': True, 'checks': [[0, 'a', []], [2, 'c', []]]},
                 {'shared_profile': False, 'checks': [[1, 'b', []]]}]
        calls = []

        def execute(index, name, args, project, isolate):
            calls.append((name, isolate))
            if name == 'b':
                raise RuntimeError('controlled lane failure')

        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(RuntimeError):
                CORE.run_shard_lanes(lanes, Path(directory), execute)
        self.assertIn(('b', True), calls)
        self.assertTrue(all(isolate == (name == 'b') for name, isolate in calls))


class FeaturePackReplayTest(unittest.TestCase):
    def test_feature_cases_are_real_checks_with_their_own_markers(self):
        path = Path(__file__).parents[1]
        spec = importlib.util.spec_from_file_location("check_feature_ui523", path / "tools/check_feature_ui523.py")
        runner = importlib.util.module_from_spec(spec)
        with mock.patch.dict(sys.modules, {"ci_core": CORE}):
            spec.loader.exec_module(runner)
        self.assertEqual(len(runner.CASES), 21)
        for name, (marker, needed, outcome) in runner.CASES.items():
            self.assertIn(name, dict(CORE.CHECKS))
            self.assertIn(marker, (path / "tests" / (name + ".gd")).read_text(encoding="utf-8"))
            self.assertTrue(needed and outcome)
        listing = io.StringIO()
        with mock.patch.object(sys, "argv", ["runner", "--list"]), contextlib.redirect_stdout(listing):
            self.assertEqual(runner.main(), 0)
        self.assertEqual(len(listing.getvalue().splitlines()), 21)

    def test_replay_rejects_a_skipped_transaction_and_uses_private_profiles(self):
        path = Path(__file__).parents[1]
        spec = importlib.util.spec_from_file_location("check_feature_ui523", path / "tools/check_feature_ui523.py")
        runner = importlib.util.module_from_spec(spec)
        with mock.patch.dict(sys.modules, {"ci_core": CORE}):
            spec.loader.exec_module(runner)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "ui").mkdir()
            (root / "ui/receipt.json").write_text("{}")
            args = ["runner", "--godot", sys.executable, "--pack", directory, "--map-pack", directory,
                    "--only", "original_ui_trade_window_test"]
            with mock.patch.object(sys, "platform", "linux"), mock.patch.object(sys, "argv", args), \
                    mock.patch.object(CORE, "stage"), mock.patch.object(CORE, "run"), \
                    mock.patch.object(CORE, "CHECK_TIMEOUT"), mock.patch.object(CORE, "STALL_AFTER_ERROR"), \
                    mock.patch.object(CORE, "run_check", return_value={"status": "skipped"}) as execute:
                self.assertEqual(runner.main(), 1)
                self.assertTrue(execute.call_args.kwargs["isolate_profile"])
                command = execute.call_args.args[1]
                for arg in ["--main", "--pack=" + str(root.resolve() / "ui"), "--source523-pack=" + str(root.resolve())]:
                    self.assertIn(arg, command)


class CorePackOptionsTest(unittest.TestCase):
    def test_pack_run_also_passes_the_installed_ui_pack(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / 'source523'
            (root / 'ui').mkdir(parents=True)
            self.assertEqual(CORE.with_ui_pack_arg(['--source523-pack=' + str(root)]), ['--source523-pack=' + str(root)])
            (root / 'ui' / 'receipt.json').write_text('{}')
            self.assertEqual(CORE.with_ui_pack_arg(['--source523-pack=' + str(root)]),
                             ['--source523-pack=' + str(root), '--pack=' + str(root / 'ui')])
            self.assertEqual(CORE.with_ui_pack_arg(['--source523-pack=' + str(root), '--pack=/elsewhere']),
                             ['--source523-pack=' + str(root), '--pack=/elsewhere'])
        # The required gate passes no pack: nothing is added.
        self.assertEqual(CORE.with_ui_pack_arg([]), [])

    def test_unexpected_skips_ignore_only_allowlisted_checks(self):
        skipped = [['a_test', 'no pack'], ['gl_test', 'needs GL']]
        self.assertEqual(CORE.unexpected_skips(skipped, {'gl_test': 'headless'}), [['a_test', 'no pack']])
        self.assertEqual(CORE.unexpected_skips(skipped, {'a_test': 'x', 'gl_test': 'y'}), [])

    def test_allowlist_names_are_real_checks_with_reasons(self):
        allowed = json.loads((Path(__file__).parents[1] / 'tools/ci_source523_allowed_skips.json').read_text())['allowed']
        names = {name for name, _ in CORE.CHECKS}
        for name, reason in allowed.items():
            self.assertIn(name, names)
            self.assertTrue(reason.strip())

    def test_keep_going_runs_every_check_and_reports_each_failure(self):
        failing = {'loading_screen_test', 'obstacle_detour_test'}
        plan = CORE.plan_shards(CORE.CHECKS, 5, 3, CORE.load_shard_weights())
        shard = next(i for i, lanes in enumerate(plan) if any(e[1] in failing for l in lanes for e in l['checks']))
        planned = [e[1] for l in plan[shard] for e in l['checks']]

        def fake_run(command, path, log, env, timeout, marker=''):
            name = command[-1].rsplit('/', 1)[-1][:-3] if command[-1].endswith('.gd') else ''
            if name in failing:
                raise RuntimeError(name + '.txt: exit=1')
            return {'status': 'passed', 'reason': ''}

        with tempfile.TemporaryDirectory() as temporary:
            logs = Path(temporary) / 'logs'
            (Path(temporary) / 's').mkdir()
            arguments = ['ci_core.py', '--stage', str(Path(temporary) / 's'), '--godot', 'g', '--logs', str(logs),
                         '--shards', '5', '--shard-lanes', '3', '--shard', str(shard), '--keep-going']
            with mock.patch.object(sys, 'argv', arguments), \
                 mock.patch.object(CORE, 'stage', return_value={'files': []}), \
                 mock.patch.object(CORE, 'run', side_effect=fake_run), \
                 mock.patch.dict(os.environ, {'TWILIGHT_SOURCE_MAP_PACK': 'x'}), \
                 contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(RuntimeError):
                    CORE.main()
            receipt = json.loads((logs / CORE.SHARD_RESULT).read_text())
        expected_failures = [n for n in planned if n in failing]
        self.assertEqual(len(receipt['failures']), len(expected_failures))
        self.assertEqual(len(receipt['completed']), len(planned) - len(expected_failures))

    def test_user_arg_and_timeout_reach_every_check(self):
        with tempfile.TemporaryDirectory() as temporary:
            pack = Path(temporary) / 'pack'
            (pack / 'tables').mkdir(parents=True)
            (pack / 'tables/source.zip').write_bytes(b'original tables')
            arguments = ['ci_core.py', '--stage', str(Path(temporary) / 's'), '--godot', 'g',
                         '--logs', str(Path(temporary) / 'logs'), '--check-timeout', '900',
                         f'--user-arg=--source523-pack={pack}']
            with mock.patch.object(sys, 'argv', arguments), \
                 mock.patch.object(CORE, 'stage', return_value={'files': []}), \
                 mock.patch.object(CORE, 'run', return_value={'status': 'passed', 'reason': ''}) as launch, \
                 mock.patch.object(CORE, 'CHECK_TIMEOUT', 180), \
                 mock.patch.dict(os.environ, {'TWILIGHT_SOURCE_MAP_PACK': 'x'}), \
                 contextlib.redirect_stdout(io.StringIO()):
                CORE.main()
                self.assertEqual(CORE.CHECK_TIMEOUT, 900)
        scripts = [c for c in launch.call_args_list if '--script' in c.args[0]]
        self.assertEqual(len(scripts), len(CORE.CHECKS))
        for call in scripts:
            self.assertEqual(call.args[0][-1], f'--source523-pack={pack}')
            self.assertEqual(call.args[4], 900)
        cached = [c.args[0] for c in scripts if c.args[0][-2] == '--cached-frames']
        self.assertTrue(cached)


class CoreStallWatchTest(unittest.TestCase):
    def call(self, script, timeout=30, stall=2, marker='DONE'):
        with tempfile.TemporaryDirectory() as temporary, \
             mock.patch.object(CORE, 'STALL_AFTER_ERROR', stall), \
             contextlib.redirect_stdout(io.StringIO()):
            root = Path(temporary)
            return CORE.run([sys.executable, '-c', script], root, root / 'log.txt', os.environ.copy(), timeout, marker)

    def test_silence_after_script_error_fails_fast(self):
        script = 'import sys,time; print("SCRIPT ERROR: controlled", flush=True); time.sleep(60)'
        started = time.monotonic()
        with self.assertRaisesRegex(RuntimeError, r'stalled 2s after SCRIPT ERROR'):
            self.call(script, timeout=60, stall=2)
        self.assertLess(time.monotonic() - started, 20)

    def test_long_quiet_run_without_error_keeps_its_full_timeout(self):
        script = 'import time; time.sleep(4); print("DONE {\\"failures\\": []}", flush=True)'
        self.assertEqual(self.call(script, timeout=30, stall=1)['status'], 'passed')

    def test_overall_timeout_still_raises_timeout_expired(self):
        with self.assertRaises(subprocess.TimeoutExpired):
            self.call('import time; time.sleep(30)', timeout=2, stall=1)

    def test_error_with_ongoing_output_is_judged_normally(self):
        script = ('import time\nprint("SCRIPT ERROR: x", flush=True)\n'
                  'for i in range(4):\n  time.sleep(0.6); print("tick", flush=True)\n')
        with self.assertRaisesRegex(RuntimeError, r'exit=0, errors=1'):
            self.call(script, timeout=30, stall=2)


class CorePackCheckConfigTest(unittest.TestCase):
    def test_committed_config_names_real_checks_with_reasons(self):
        timeouts, extra = CORE.load_pack_check_config(Path(__file__).parents[1] / 'tools/ci_source523_pack_checks.json')
        self.assertEqual(timeouts.get('quickslot_ui_paths523_main_test'), 2700)

    def test_unknown_check_or_missing_reason_is_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'c.json'
            for checks in ({'no_such_test': {'timeout': 5, 'reason': 'x'}},
                           {'loading_screen_test': {'timeout': 5}}):
                path.write_text(json.dumps({'checks': checks}))
                with self.subTest(checks=checks), self.assertRaises(ValueError):
                    CORE.load_pack_check_config(path)


class CorePackCheckInputsTest(unittest.TestCase):
    CONFIG = Path(__file__).parents[1] / 'tools/ci_source523_pack_checks.json'

    def config(self, directory, entry):
        path = Path(directory) / 'c.json'
        path.write_text(json.dumps({'checks': {'loading_screen_test': {'reason': 'x', **entry}}}))
        return path

    def test_paths_name_the_extracted_pack(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / 'source523'
            (root / 'ui').mkdir(parents=True)
            env, display = CORE.load_pack_check_inputs(self.config(directory, {'env': {'TWILIGHT_X': '{pack}/ui'}, 'display': True}), root)
            self.assertEqual((env, display), ({'loading_screen_test': {'TWILIGHT_X': str(root / 'ui')}}, {'loading_screen_test'}))
            # A path the pack lacks would only skip the check: it fails instead.
            for wrong in ({'TWILIGHT_X': '{pack}/missing'}, {'PATH': '{pack}/ui'}):
                with self.subTest(wrong), self.assertRaises(ValueError):
                    CORE.load_pack_check_inputs(self.config(directory, {'env': wrong}), root)
            # Without a pack (the verify job) nothing is resolved.
            self.assertEqual(CORE.load_pack_check_inputs(self.config(directory, {'env': {'TWILIGHT_X': '{pack}/ui'}}), None), ({}, set()))

    def test_every_variable_is_read_by_its_check(self):
        root = Path(__file__).parents[1]
        for name, entry in json.loads(self.CONFIG.read_text())['checks'].items():
            source = (root / 'tests' / (name + '.gd')).read_text(encoding='utf-8')
            for key in entry.get('env', {}):
                self.assertIn(key, source, name)

    def test_checks_that_say_they_need_a_display_get_one(self):
        # Such a check reports a skipped part in a headless run, which fails the full pack run.
        display = CORE.load_pack_check_inputs(self.CONFIG, None)[1]
        says = {name for name, _ in CORE.CHECKS
                if '"a GL display' in (Path(__file__).parent / f'{name}.gd').read_text(encoding='utf-8')}
        self.assertIn('ui_blend_root_destination_alpha_main_test', says)
        self.assertEqual(says - display, set())

    def test_only_display_checks_leave_headless(self):
        self.assertEqual(CORE.check_command('godot', Path('/p'), 'a_test', False)[:2], ['godot', '--headless'])
        command = CORE.check_command('godot', Path('/p'), 'a_test', True)
        self.assertNotIn('--headless', command)
        self.assertIn('gl_compatibility', command)
        # A check that now gets a display may not stay on the list of accepted skips.
        display = CORE.load_pack_check_inputs(self.CONFIG, None)[1]
        allowed = json.loads((Path(__file__).parents[1] / 'tools/ci_source523_allowed_skips.json').read_text())['allowed']
        self.assertTrue(display)
        self.assertFalse(display & set(allowed))
        workflow = (Path(__file__).parents[1] / '.github/workflows/core-source523-pack.yml').read_text()
        self.assertIn('DISPLAY=:99', workflow)


class CoreLogNameTest(unittest.TestCase):
    def test_every_check_variant_writes_its_own_log(self):
        # Sharded lanes can run two argument variants of one test at once;
        # a shared log let one variant read the other's partial output.
        names = [CORE.check_log_name(name, args) for name, args in CORE.CHECKS]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(CORE.check_log_name('x_test', []), 'x_test')
        self.assertEqual(CORE.check_log_name('x_test', ['--cached-frames']), 'x_test__cached_frames')
        for name in names:
            self.assertRegex(name, r'^\w+$')


if __name__=='__main__':unittest.main()

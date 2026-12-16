# Android engine and production scrolling probes

These read-only tools are independent of the game's export and CI configuration.
Run only from a trusted source checkout. No private game assets or crash files are needed.

## Identify the engine

Use the published APK and the official Godot 4.7.2 stable Android template_release native debug symbols ZIP (not editor symbols). With Python 3 and GNU binutils installed, run

```sh
python3 tools/android/match_engine_symbols.py "$APK" "$SYMBOLS"
```

Only the ARM64 library whose GNU build ID matches the installed APK can be used.
For offline symbolication, add `--build-id "$REPORT_BUILD_ID" --pc "$LIBRARY_RELATIVE_PC"` locally.
Use `--input-lines` for the public line table of the input, signal, call and variant functions.
Never commit device data or supply a report to hosted CI.

## Reproduce a production list replacement

From the source checkout to be tested, use absolute paths to the diagnostic script,
the official Godot 4.7.2 Linux editor and matching Linux x86_64 release template.
Choose a new empty scratch directory. The probe creates its own input-only project,
PCK and executable there. Do not use a game installation or an existing save directory.

```sh
scratch="$(mktemp -d)"
python3 "$PROBE" "$scratch/project" "$EDITOR" "$RELEASE_TEMPLATE"
```

This extracts the target checkout's ListScroll class and production item-list
methods, supplies a 3½-row viewport and empty row nodes, and dispatches screen
events through a Control. The tap selects the partially visible fourth row.
After two frames the old tree is gone and a return drag must remount the second
row without disturbing the selection. The probe checks both editor and release
exit status and requires the completion marker from both. Old builds can crash
the isolated child process. This is not an Android device or visual asset test.

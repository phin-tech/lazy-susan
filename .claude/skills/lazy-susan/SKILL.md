---
name: lazy-susan
description: Edit and drive the user's Lazy Susan launcher. Use when asked to add, change, remove or list Lazy Susan shortcuts, groups, prompted actions or dynamic groups, to trigger one from a script, or to offer another app's commands to Lazy Susan.
---

# Lazy Susan

Lazy Susan has no CLI. Its interface is `config.json` plus `lazysusan://` URLs opened with `open`. URLs return nothing:
confirm a change by reading the file, not from `open`'s exit code.

## Change shortcuts

1. **Find the config.** Its folder is `defaults read tech.phin.LazySusan configDir`; when that key is unset,
   `~/Library/Application Support/Lazy Susan`.
2. **Read all of it**, and list the keys used at the level you will change. If the user's key is taken, ask before
   replacing it. `?`, escape and backspace are reserved.
3. **Back it up** beside itself (`config.json.bak`), then edit only the items asked for and keep every other field.
   Items follow "Items" and "Dynamic groups" in [docs/integrations.md](../../../docs/integrations.md). Two items on one
   level never share a key.
4. **Check** with `python3 -m json.tool <config> >/dev/null`.
5. **Reload** with `open -g "lazysusan://config-reload"` straight away. The app doesn't watch the file, and an edit
   made in its Settings before the reload prompts the user to overwrite yours. A file that doesn't decode shows the
   user an alert and the old shortcuts stay loaded.

Done when the JSON check passes, the re-read file holds the change with every other item intact, and the reload ran.

## Commands

- Run with `$SHELL -c` (often fish), started by a GUI app: use absolute paths, since `PATH` usually lacks Homebrew.
- Shell startup errors appear in the failure alert ahead of the command's own. The last line is usually the real one.
- Write `{input}` unquoted: `/path/to/tool rename -- {input}`. It expands to a quoted variable.
- Run a dynamic group's `source` yourself to test it, once you know from its source or docs that it only reads state.

## Trigger a shortcut

`open "lazysusan://navigate?keys=c,g"` presses the keys in order. **It runs the action for real**; add `&execute=false`
to only show where it leads. Use the executing form when the user asked for that action to run.

The other URLs (`activate`, `hide`, `reset`, `settings`, `config-reveal`) are in the README's "URL Scheme".

## Offer another app's group

Follow "Installing a group" in [docs/integrations.md](../../../docs/integrations.md). The user answers a dialog, so
opening the URL doesn't mean it was installed: check the config.

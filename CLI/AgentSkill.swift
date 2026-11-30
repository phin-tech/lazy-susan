/// What `lazysusan agent` prints: a Skill that tells an agent what Lazy Susan does and how to
/// change it safely. Keep it in step with the code and docs/integrations.md.
enum AgentSkill {
  static let markdown = #"""
    ---
    name: lazy-susan
    description: Add, change or explain keys in Lazy Susan, the person's macOS keyboard launcher. Use when asked to put an app, URL, folder or command on a launcher or leader key, to build a menu of keys (including a live one filled by a script), to fix a Lazy Susan command that fails, or to set up its OmniWM keys.
    ---

    # Lazy Susan

    Lazy Susan is a keyboard launcher for macOS, a fork of Leader Key. The person presses their leader shortcut, then
    a sequence of single keys: each key opens a group or runs an action. "leader o m q" is the item on `q`, in the
    group on `m`, in the group on `o`.

    ## The config

    One JSON file, normally `~/Library/Application Support/Lazy Susan/config.json`. The person can move it
    (Settings > Advanced); `defaults read tech.phin.LazySusan configDir` prints the folder if they have.

    The file is the top group. This one is complete:

    ```json
    {
      "type": "group",
      "actions": [
        { "key": "t", "type": "application", "value": "/System/Applications/Utilities/Terminal.app" },
        {
          "key": "w", "type": "group", "label": "Web",
          "actions": [
            { "key": "d", "type": "url", "label": "Docs", "value": "https://example.com" },
            { "key": "s", "type": "url", "label": "Search", "value": "https://duckduckgo.com/?q={input}" },
            { "key": "f", "type": "folder", "label": "Downloads", "value": "~/Downloads" },
            { "key": "c", "type": "command", "label": "Say it", "value": "/usr/bin/say {input}" }
          ]
        },
        { "key": "p", "type": "group", "label": "Projects", "source": "/Users/me/bin/projects", "actions": [] }
      ]
    }
    ```

    - `type` is `group`, `application`, `url`, `command` or `folder`. There are no others: no keystroke type.
    - `key` is one character, and unique within its group. Every item has one.
    - A group has `actions`; anything else has `value`. `label` is what menus show. `iconPath` is optional.
    - `{input}` in a command or URL makes Lazy Susan ask for text first. A command gets it as `"$LAZYSUSAN_INPUT"`
      (don't quote `{input}` yourself); a URL gets it percent-encoded.

    ## Commands

    - They run as `$SHELL -c`, which is the person's login shell and may be fish. Write lines that work in both, or
      wrap logic in `/bin/sh -c '...'`.
    - PATH may be short. **Use absolute paths**, double-quoted if they contain spaces.
    - A command that exits non-zero puts an alert on the person's screen. If "nothing to do" exits non-zero, handle it.
    - To press another app's shortcut, use `osascript` with System Events. macOS asks the person for permission.

    ## Dynamic groups

    A group with a `source` command fills itself each time it opens (give it `"actions": []`). The command prints a
    JSON array of items, or `{ "actions": [ ... ] }`. It must exit 0 within 3 seconds. Items may leave out `key`;
    Lazy Susan assigns `1`-`9`, `0`, then letters. `"showImmediately": true` on any group skips the cheatsheet delay.

    ## Changing the config

    1. Read the file first, and change only what was asked. It is the person's own setup.
    2. Copy it to a backup beside it.
    3. Before using a key, check it's free in that group. Ask before replacing or moving something.
    4. Write valid JSON; a broken file puts an alert on screen. If it's managed by a dotfiles tool, edit that
       source too.
    5. Reload: `open -g lazysusan://config-reload`. If Settings is open with unsaved changes, Lazy Susan asks the
       person which copy to keep.

    You can't see whether a key works. Say what to press, and run its command yourself only if that's harmless.

    To offer a group and let the person approve it instead, write one group item to a file and open
    `lazysusan://install?file=<absolute path, percent-encoded>`. It adds it at the top level.

    ## URLs

    - `lazysusan://config-reload`, `config-reveal`, `settings`, `about`
    - `lazysusan://activate`, `hide`, `reset`
    - `lazysusan://navigate?keys=a,b,c` **runs** what's at those keys; add `&execute=false` to only show it. Either
      way it takes over the screen, so use it only when asked.

    ## The command-line tool

    `"/Applications/Lazy Susan.app/Contents/Helpers/lazysusan"`:

    - `agent`: print this Skill.
    - `omniwm install [--for lazysusan|leaderkey] [--key m] [--under keys] [--config file] [--replace]`: add keys
      for the OmniWM window manager. It backs the config up, keeps items the person added to that group, and rewrites
      the file's formatting. Reload afterwards. Leader Key gets no dynamic groups or `{input}`, which it lacks.
    - `omniwm group`: print that group without installing it.
    - `omniwm windows|bring|workspaces`: the items for its dynamic groups.
    - `omniwm rename [name]` and `omniwm run <omniwmctl arguments>`: what its keys run.
    - `help`: usage.
    """#
}

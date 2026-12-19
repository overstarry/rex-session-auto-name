# Session Auto Name

Renames new Rex sessions to the name of their primary terminal's current directory and keeps the name in sync as you change directories, without overwriting a name you set yourself.

## Install

On macOS (launchd) or Linux (systemd user service):

```sh
git clone https://github.com/overstarry/rex-session-auto-name
./rex-session-auto-name/install.sh
```

The installer starts a background listener and writes default settings to
`~/.config/rex/session-auto-name.lua` if that file does not exist yet. Run it
again after moving the folder or updating the plugin.

To stop it, run `uninstall.sh` from the same folder. Your settings are kept.

To try it once without installing:

```sh
rex do ./listener.lua --all
```

Only sessions created after the listener starts are tracked. Existing sessions
are never renamed.

## Settings

Settings live in `~/.config/rex/session-auto-name.lua` and return a Lua table.
Copy `session-auto-name.example.lua` as a starting point. Every option has a
default, so an empty file or a missing file works.

| Option | Default | Description |
| --- | --- | --- |
| `enabled` | `true` | Set to `false` to stop renaming without stopping the listener. |
| `prefix` | `""` | Text put before the directory name. |
| `max_length` | `48` | Maximum length of the final session label. |
| `keep_manual` | `true` | Stop renaming a session after you rename it yourself. |
| `only_generated` | `true` | Only track new sessions whose label is a server-generated codename; leave sessions created with an explicit label alone. |
| `debounce_ms` | `300` | Wait this long after the last directory change before renaming. |
| `ignore` | `{}` | Lua patterns of directory names to skip. |
| `debug` | `false` | Log each rename and decision. |

The listener reads the config once, when it starts. Restart it after changing
the file (`uninstall.sh && install.sh`, or `rex do ./listener.lua --all` for a
manual run).

## Behavior

- Each new session starts with the server's generated name. The first
  directory the primary terminal reports replaces it. Sessions created with an
  explicit label (for example `rex new build`) are not tracked while
  `only_generated` is `true`.
- The primary terminal is the first terminal block in the session. Directory
  changes in other panes are ignored so the name does not flip between them.
- Directory names come from `terminal.pwd_changed` when the shell reports its
  working directory, and from `terminal.process_changed` otherwise.
- If you rename a session yourself, the listener leaves that session alone.
  Renaming it back to the generated default name lets the listener take over
  again.
- `session_label_changed` is used only to detect manual renames, never to
  trigger a rename, so the listener cannot loop on its own changes.

## Platforms

Works wherever `rex do` works. The included `install.sh` sets up launchd on
macOS and a systemd user service on Linux.

## What it reads and runs

The listener is Lua run by `rex do`. It reads
`~/.config/rex/session-auto-name.lua` and uses the Rex Lua API to watch events
and set session labels. It does not run any external commands or modify files
other than the log written by launchd.

## License

MIT

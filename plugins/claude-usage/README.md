# Claude Usage

How much of your Claude Code limits is used: the 5-hour session as a big sticker, then each weekly
limit (all models, and per model when your plan has one) as a meter of what's used with the words
for how much is used, when it resets ("Resets in 2 h 14 min · 17:30"), your plan, and extra usage when
it's on. Amber from 80 % used. A **Refresh** key checks now.

Add it from Edit Desktop's shelf. It checks every **Check every** minutes (Settings > Desktop >
Plugins > Claude Usage, default 5), only while the widget is on screen.

**Alert me when it resets** (off by default) sends a desktop notification when a limit you've
used resets, checked each minute against the last numbers, so it still fires with the widget off
screen or after a suspend. It uses `notify-send`, or the same call over D-Bus (`gdbus`) when
`notify-send` isn't installed.

- The numbers are the ones Claude Code's `/usage` shows, from Anthropic's usage endpoint
  (`api.anthropic.com/api/oauth/usage`), which isn't a documented API and may change.
- It uses Claude Code's own sign-in: the token in `~/.claude/.credentials.json` (or
  `$CLAUDE_CONFIG_DIR`), read at each check and handed to `curl` on stdin, never on a command line.
  It is sent only to api.anthropic.com. It never refreshes the token; when that runs out the widget
  says so, and running `claude` once fixes it. An API-key login has no such limits to show.
- Needs `jq` and `curl`.

Files: `Service.qml` (the checking), `Widget.qml` (what it draws), `Usage.js` (pure functions),
`kit/`. Tests: `sh sekaipop/tests/plugin-widgets-test/run.sh claude-usage`.

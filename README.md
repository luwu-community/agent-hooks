# agent-hooks

Claude Code hooks for Luwu's repositories. They run the [house-rules](https://github.com/luwu-community/house-rules) linter on what an
agent writes, protect text that people wrote, and look after Luwu's branches.

## Setting it up

You need a seal built with Luwu, `rg`, `git`, and GNU `find`. The hooks have only run on Linux.

1. Clone this repository and `house-rules` into the same folder. Run `seal setup project` in both for seal's typedefs.
2. Copy `config.example.luwon` to `config.luwon` when `seal` on your PATH isn't built with Luwu. The paths of your projects go
   in `house-rules`'s `config.luwon`. A check about a project you don't have does nothing.
3. Register the hooks in `~/.claude/settings.json`. Replace `<clone>` with the path to your clone:

```json
{
  "hooks": {
    "PreToolUse": [
      { "matcher": "Edit|Write", "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh pre-edit" }] },
      { "matcher": "Bash", "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh pre-bash" }] }
    ],
    "PostToolUse": [
      { "matcher": "Edit|Write", "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh edit" }] },
      { "matcher": "Bash", "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh post-bash" }] }
    ],
    "PostToolUseFailure": [
      { "matcher": "Bash", "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh post-bash" }] }
    ],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh prompt", "timeout": 5 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh stop" }] }],
    "SubagentStop": [{ "hooks": [{ "type": "command", "command": "<clone>/hooks/hook.sh stop" }] }]
  }
}
```

## What the hooks do

Claude Code runs the gate through `hooks/hook.sh`, as registered in `~/.claude/settings.json`. The `Edit`, `Write`, and `Bash`
hooks note the prose an agent writes without saying anything. When the agent finishes, the stop hook checks what's still
in the files and sends back the flags, website pages first. An agent is held back three times at most.

The hooks read website strings, markdown paragraphs, and comments. They skip `CLAUDE.md` files, `/tmp`, and `~/.claude`.
Luwu's C++ error and lint messages get extra rules on top of the usual ones. Flags for these messages are listed first.

A new `luaL_error` or `luaG_runerror` call in Luwu's C++ is refused by `Edit` and `Write`, or reported right after a script adds one. On
a branch with `lua_pusherror`, only an `// allow(structured-error): <why>` comment above the call lets it through. Elsewhere a
`// TODO: replace with Error.<Variant> in try-expressions` comment does too. Run
`rg "TODO: replace with Error\."` to find them all.

### When a rule stops an agent

The [house-rules pages](https://github.com/luwu-community/house-rules#the-rules) explain each rule. The hooks decide what happens when an agent breaks one:

- **The edit is refused:** most C++ rules, `copied-code`, `long-function`, and `crowded-struct` for types with more than 30 fields. A `Bash`
  command can't be refused for this, and the agent hears about the problem right after the command.
- **The agent hears about it right after the edit:** `similar-code`.
- **The agent hears about it when it finishes:** prose rules, the rules for Luwu code, C++ rules marked "less certain", `repeated-message`, and
  `crowded-struct` in C++ for types with 21 to 30 fields. A problem that's fixed by then isn't mentioned.

C++ and size rules only look at what the agent changed. Older problems and moved code aren't flagged.

### "Table field" in Luwu

A table in Luwu has properties, which are made of a key and a value. Luau calls them fields, and Luwu changed that on purpose. Only classes, objects, and traits have fields. In Luwu's checkout
and its worktrees, `hooks/terms.luwu` blocks text that calls a table's property a field:

- An `Edit` or `Write` that adds "table field" to a comment, a doc, or an error message is refused. So is one that adds a name such
  as `tableField`, unless the last commit already has that name.
- After a command that did the same, the agent hears about it right away. The stop hook holds the agent back until the text is fixed.

Text that was already there passes, and so do quoted phrases, `CLAUDE.md` files, and vendored code. An `allow(table-field): <why>`
comment above the text lets it through. Upstream's wording is no reason for one: text ported from Luau changes too. Upstream's
comments are otherwise protected, but an agent can correct "field" to "property" in one that's about a table.

### Python and installers

- `python_instead` in `config.luwon` bans `python`, `pip`, and `pipx`. A `Bash` command that runs one is refused, and the agent is told to
  use what the setting says. `uv run python` still works.
- `cargo install`, `npm install -g`, and similar commands are refused when pacman or the AUR has the package. An
  `# allow(other-installer): <why>` comment in the command lets it through. This only happens on a computer with `pacman`.

### Commands for you to run

Claude Code's `!` prefix only works in its terminal. Set `terminal` in `config.luwon` to where you run commands by hand, such as
`Termux over SSH`, when you use the app. The stop hook then sends an agent back when its reply tells you to type a command with `!`, three times at most.

### Password dialogs while you're away

`sudo`, `pkexec`, `firewall-cmd`, and similar commands can open a password dialog on the computer's screen. Nobody can answer it when you're
steering Claude from your phone. While the screen is locked or no monitor is on, `hooks/elevation.luwu` refuses a `Bash` command that contains one of them, and
none of the command runs. The agent is told to ask you to run it yourself in `terminal` and to say what it's for.

- Commands that only read are refused when they can ask. `firewall-cmd --list-all` is one.
- Commands that never ask still run, such as `sudo -n`, `systemctl --user`, and `systemctl status`.
- The hook looks inside substitutions, heredocs given to a shell, `bash -c`, and wrappers like `timeout` and `xargs`. Script files and what
  other programs start aren't checked.

The list of programs is at the top of `hooks/elevation.luwu`. `loginctl` says whether the screen is locked. That covers a
monitor that sleeps, because Linux can list it as on. A monitor is on when it's connected and powered in `/sys/class/drm`. A computer that
lists no monitors and has no locked screen is never treated as unattended.

### Luwu branches and their pipeline files

Two checks in `hooks/pipeline.luwu` look at Luwu's git branches after a command runs. They only run in a checkout that has the
`pipeline.ignore.d` folder.

- **A new branch needs a file:** when a command makes a branch or gives one a worktree in `luwu-worktrees`, and
  `pipeline.ignore.d/branches/<branch>.luwon` doesn't exist, the agent hears about it right away. The stop hook holds the agent back
  until the file exists, the branch is deleted, or its commits are merged into a branch that has a file. Detached worktrees
  need no file. Neither do branches named `scratch...`, `backup/...`, or `resolved/...` outside `luwu-worktrees`.
- **A rebuild should leave notes:** when an agent rebuilds `integration`, it gets one reminder with the branches whose new
  commits came in without a history entry or a change to the branch's file. Nothing is held back.

### Temporary files

Many computers keep `/tmp` in memory, and every session shares it. When it's full, other sessions' builds and tests fail.
`hooks/leftovers.luwu` finds what a session left there: the contents of its scratch folder, and anything else its commands made
right under `/tmp`. Files that a background command makes after it started aren't noticed.

- When a session with 300 MB or more finishes, the stop hook lists the largest files and folders and asks the agent to delete
  what it's done with.
- The agent hears about the same files again after another 300 MB or six hours.
- Subagents hear nothing. What they made is on the session's list.
- The hooks never delete a file themselves.

Set `temp` in `config.luwon` when the folder isn't `/tmp`.

### A script of your own for prompts

`hook.sh prompt` runs the script that `prompt_script` names in `config.luwon`, each time the user sends a prompt. The script gets the path
of a file with the input Claude Code gave the hook. Anything it prints is added to the prompt for Claude to read, such as a note that the
prompt was dictated.

The hook never blocks a prompt. When the script fails, takes longer than three seconds, or doesn't exist, nothing is added.
Without the setting, the hook does nothing.

### People's wording

Git can't say whether a person or an agent wrote a sentence, because agents commit as the user. Claude Code's transcripts
can. They hold every edit an agent made and every message the user typed. `hooks/wording.luwu` finds who had a sentence
first, and the hooks protect people's sentences in three places.

**The Luwu website.**

- An `Edit` or `Write` that changes or removes a sentence is refused unless a transcript shows that an agent wrote the sentence
  first. Text the user typed in a message or chose in copyreview is always the user's.
- An agent hears about a command that did the same right after it ran, and the stop hook holds the agent back until the wording
  is on a page again.
- Changes to punctuation, inline code, and phrases under four words pass. Moved text passes once the new page has it.

**Luwu's RFCs.** The pipeline's branch files say who wrote each one:

- An RFC written by people can't be edited at all, not even to add text.
- One that a person and an agent worked on, or that no branch file lists, follows the website's rule.
- In one that only an agent drafted, just what the user typed or chose is protected.

**Comments in code.** An agent can delete a comment together with its code. When the code stays, these comments can't be
reworded:

- Comments that git credits to someone other than the user, such as an upstream author or a contributor.
- Comments that start with a contributor's name, as in `sam: this stays slow on purpose`.
- Comments in the first person or about upstream, unless a transcript shows an agent writing them first or they start with
  `Luwu`.
- Comments the user typed in a message.

When the user asks for a change, the agent quotes the message. The hook looks for those words in the messages the user typed in
the last day, and the file can then be changed for 12 hours:

```text
seal hooks/who.luwu <file>                       lists every sentence with its writer
seal hooks/who.luwu count <file>...              only counts them
seal hooks/who.luwu permit <file> "<request>"    allows the changes the user asked for
```

Transcripts are deleted after about 30 days. Once a day the stop hook starts a scan in the background that saves the
writer of each new sentence on the website and in the RFCs in `~/.local/share/agent-hooks/wording.tsv`. Keep that file: it can't be made again.

## License

MIT, in `LICENSE.txt`.

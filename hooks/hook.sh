#!/usr/bin/env bash
# Claude Code hooks for the prose gate. `hook.sh edit` follows Edit and Write. `hook.sh pre-bash` and
# `hook.sh post-bash` surround Bash. `hook.sh stop` runs when an agent finishes. `hook.sh pre-edit` refuses new
# `luaL_error` calls, C++ that breaks a rule, copies of existing code, and additions to code that is too big. Exit 2
# shows stderr to the agent. `hook.sh prompt` runs the user's own script on each prompt, and never holds one up.
dir=$(dirname "$(readlink -f "$0")")
# the seal in config.luwon, else the one in AGENT_HOOKS_SEAL, else the one on PATH
config=${AGENT_HOOKS_CONFIG:-$dir/../config.luwon}
setting() { sed -n "s/^ *$1 *= *\"\([^\"]*\)\".*/\1/p" "$config" 2>/dev/null | head -n 1; }
seal=$(setting seal)
seal=${seal:-${AGENT_HOOKS_SEAL:-seal}}
seal=${seal/#\~\//$HOME/}
command -v "$seal" >/dev/null || exit 0
input=$(mktemp) || exit 0
trap 'rm -f "$input"' EXIT
cat > "$input"
case "${1:-edit}" in
    edit)
        "$seal" "$dir/edit_hook.luwu" "$input" >/dev/null
        [ $? -eq 2 ] && exit 2
        ;;
    pre-bash)
        # an error in the hook itself stays out of the agent's way
        said=$("$seal" "$dir/bash_hook.luwu" pre "$input" 2>&1 >/dev/null)
        [ $? -eq 2 ] && printf '%s\n' "$said" >&2 && exit 2
        ;;
    post-bash)
        "$seal" "$dir/bash_hook.luwu" post "$input"
        [ $? -eq 2 ] && exit 2
        ;;
    pre-edit)
        "$seal" "$dir/guard_hook.luwu" "$input"
        [ $? -eq 2 ] && exit 2
        ;;
    prompt)
        script=$(setting prompt_script)
        script=${script/#\~\//$HOME/}
        [ -f "$script" ] || exit 0
        # a script that fails or takes too long adds nothing to the prompt
        note=$(timeout -k 1 3 "$seal" "$script" "$input" 2>/dev/null </dev/null) && printf '%s' "$note"
        ;;
    stop)
        # Once a day, save who wrote each sentence. Claude Code deletes transcripts after about 30 days.
        nohup nice -n 19 "$seal" "$dir/who.luwu" daily >/dev/null 2>&1 &
        "$seal" "$dir/stop_hook.luwu" "$input"
        [ $? -eq 2 ] && exit 2
        ;;
esac
exit 0

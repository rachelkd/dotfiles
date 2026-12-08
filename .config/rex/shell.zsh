# Reports the directory (OSC 7) and each prompt (OSC 133) to Rex, and marks a
# command that ran 10s or more as done or error (OSC 7501) so its tab is flagged.
# Ctrl+C (exit 130) isn't marked.
# Also saves the running command line, and removes it when the command ends, so a
# line left over when the pane's shell starts was cut off by a server restart, and
# the shell reruns it at its first prompt. Only the pane's own login shell saves,
# not shells inside its programs, such as nvim's terminal.

if [[ -o login ]]; then
  _rex_command_file=${TMPDIR:-/tmp/}rex_commands/$REX_BLOCK
  [[ -d ${_rex_command_file:h} ]] || mkdir -p ${_rex_command_file:h}
fi

_rex_preexec() {
  _rex_cmd=$1
  _rex_start=$SECONDS
  [[ -n $_rex_command_file ]] && print -rn -- "$1" >| $_rex_command_file
}

_rex_precmd() {
  local code=$?
  unset REX_RESTORED
  # A server restart hangs up the terminal, which kills the command but not this
  # shell, so this write fails. The command's line then stays for the next shell.
  printf '\e]7;file://%s%s\a' $HOST $PWD 2>/dev/null || return
  if [[ -n $_rex_start ]]; then
    [[ -n $_rex_command_file ]] && rm -f $_rex_command_file
    if (( SECONDS - _rex_start >= 10 && code != 130 )); then
      local state=done
      (( code )) && state=error
      local msg=$(print -rn -- "${${_rex_cmd//[[:cntrl:]]/ }[1,200]}" | base64)
      printf '\e]7501;state=%s:app=zsh:msg=%s\e\\' $state $msg
    fi
    unset _rex_start
  fi
  printf '\e]133;A\a'
}

# Rex resumes Claude and Codex itself. REX_RESTORED makes nvim reopen its session
# (see ~/.config/nvim/lua/config/options.lua).
_rex_restore() {
  add-zle-hook-widget -d line-init _rex_restore
  local line=$(<$_rex_command_file)
  local words=(${(z)line})
  local program=${${aliases[$words[1]]:-$words[1]}%% *}
  [[ $program == (claude|codex) ]] && return
  [[ $program == nvim ]] && export REX_RESTORED=1
  BUFFER=$line
  zle accept-line
}

autoload -Uz add-zsh-hook add-zle-hook-widget
add-zsh-hook preexec _rex_preexec
add-zsh-hook precmd _rex_precmd
# A shell started by another one in the pane, as by `zsh -l` or `exec zsh -l`, would
# rerun the line that started it, so only a shell whose parent isn't one restores
if [[ -s $_rex_command_file ]] && (( _rex_shell_pid != $$ && _rex_shell_pid != PPID )); then
  add-zle-hook-widget line-init _rex_restore
fi
export _rex_shell_pid=$$

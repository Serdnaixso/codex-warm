Keeps a Codex 5-hour usage window running while the PC is off (cloud half of `~/.local/bin/codex-warm`).
`state/next` = when the current window ends (Unix time); both halves update it. Secret `CODEX_AUTH` = a Codex login copy without its refresh token, re-uploaded by the PC whenever the login changes.
Pause: Actions tab > warm > Disable workflow.

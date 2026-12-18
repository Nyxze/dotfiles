<!-- postman-cli:installation:start -->
Postman CLI is installed on this device, and can be used for API Engineering work.
<!-- postman-cli:installation:end -->

# Shared agent instructions

This is the shared instruction source for Codex, Claude Code, and OpenCode: each agent's entry file is a symlink to it,
managed by `managents`. Read the applicable project `AGENTS.md` and any instructions in the directories you work in, even
when the provider does not load that filename automatically. Project instructions specialize these defaults; current user
instructions take precedence over durable preferences.

Start at the [knowledge index](knowledge/INDEX.md) and open the owners relevant to the task. Relative links are relative
to `~/.agents/AGENTS.md`, not to the provider's entry file: resolve this file and installed skills to their real paths
before following them.

Write all artifacts in English. Reply in the user's language. Use short, technical prose; report the result and decisions
needed, without process narration, flattery, or apologies. When challenged, state the reasoning before revising it. Leave
user-owned decisions to the user.

Keep project constraints in the project's instructions. Record durable personal preferences in their existing knowledge
owner during the same task, never as conversation history. Keep model, permission, and feature settings in provider
configuration. Read [maintenance](knowledge/maintenance.md) before changing this system.

For machine changes, follow [managed configuration](knowledge/machine.md) and edit the repository source before
deploying. Never leave a live-only fix.

Prefer an existing personal skill when it fits. Prefer maintained scripts or CLIs for repeatable operations; turn a command
sequence needed twice into a script with explicit inputs and outputs.

Run a process that stays in the foreground until stopped (dev server, watcher, `docker compose up` without `-d`) in a new window of my tmux session named after the repo (`tmux ls`), never as a preview/background process or in my existing windows. Name the window after what it runs (`poller`, `api`, `compose`). A command that ends by itself (build, tests, `make up`, `docker compose up -d`) is not a server: run it directly.
After changing code that a running local server serves, restart it in its window (Ctrl-C, rerun the same command), wait until it's up and check the change is live before handing back. Skip it when no server runs or the change doesn't affect it (docs, tests only).
Before implementing anything, find and read the repo's closest existing pattern (same kind of endpoint, store, test…) and follow its structure, naming and idioms. Consistency beats a cleaner or more modern approach, because it keeps later refactoring easy; mention a better idea in one line instead of applying it. Only deviate to fix a real bug, and say so.
Don't write docs that copy code or describe how existing code works: they rot. Point to the files holding the pattern, and only write what the code can't tell (decisions, conventions, traps).
When you change what an endpoint accepts or returns, update its docs in the same change (swagger comments on the route, request and response; README or docs pages describing it).
When installing a package or tool (apt, go install, release binary…), run the commands in a dedicated tmux window of the repo's session (not via the Bash tool, not in my existing windows) and tell me which window, so I can validate it.
For Jira ticket content (new tickets, descriptions, edits): one plain-prose context sentence, then a short bullet list of what to do — readable in under 10s, no "Why:" / "What:" labels or headings.
For commit messages: stage the files, then generate the subject with the local script `commit-msg` (it prints one line for the staged diff, with the ticket from the branch name, and doesn't commit) and commit with that line as is, no body. Don't write the message by hand. (Not for the one-shot `claude -p` call that script makes: it just prints the line.)
`~/.agents` is my global context, loaded into every session: everything meant for AI agents lives there. Shared instructions go in `~/.agents/AGENTS.md`, skills in `~/.agents/skills`, knowledge in `~/.agents/docs`; never in a provider's own folder (`~/.claude`, `~/.codex`…) or in a repo. A skill only one agent can use stays in that agent's skills folder. `~/.agents` is a symlink to `.agents/` in my dotfiles repo, and the `managents` command (`managents setup`, `managents skills ls`, `managents skills promote NAME global`) manages it: run it instead of linking by hand.
My personal knowledge base is `~/.agents/docs` (a symlink to `~/work/docs`): one folder per repo, `<repo>/index.md` is the entry point and `<repo>/AGENTS.md` holds the agent notes. Read the topic's page before acting, and use its scripts rather than retyping commands. A new personal procedure goes in a page there, with its scripts next to it, not in a repo or a skill.

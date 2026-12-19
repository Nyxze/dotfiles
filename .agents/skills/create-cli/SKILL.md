---
name: create-cli
description: >
  Design, implement, or revise a command-line interface, including small local
  utilities and larger public or scriptable commands. Use when choosing command
  names, arguments, flags, subcommands, defaults, help, output, error/exit
  behavior, prompts, configuration, or safe operation. Skip routine use or
  troubleshooting of an existing CLI when its interface is outside the task.
---

# Create CLI

Use the [CLI guidelines](references/cli-guidelines.md) as a design reference.
The commands people will actually run determine which conventions apply.

## Start with the task

- Identify the user's objective and the common invocation. For an existing
  project, inspect its commands, help, tests, installation and dependencies.
  Preserve established conventions and existing callers.
- Infer reversible defaults from the stated task and context. Ask a focused
  question only when the answer materially changes the interface and is
  unavailable from existing evidence.
- Choose the smallest interface covering the real workflow. A single command
  or flag may suffice. Use subcommands when operations have distinct inputs
  or purposes. Give a default action an obvious meaning.
- Keep host-specific values outside reusable source files. Discover available
  interfaces, configuration and targets when possible. Accept explicit inputs
  for cases where discovery cannot determine the desired value.

## Interface and behavior

- Use a familiar lowercase name and check for collisions. Provide `-h` and
  `--help`, descriptions, useful defaults, a few realistic examples and units
  or ranges for numerical arguments. Use a standard parser where appropriate.
- Make common tasks short. Include each flag, subcommand or configuration
  layer for a concrete use case. Features such as `--version`, completions,
  config files, `--json`, `--quiet`, `--no-input` and explicit color controls
  depend on distribution, consumers, and actual interactive or formatted
  behavior.
- Put results on stdout and errors on stderr. Report long-running operations
  before waiting, include units and scope for measured values, and explain
  missing data. Human output should identify the result and the next useful
  action without requiring the reader to interpret raw command output.
- Provide structured output when scripts consume the result. Keep its fields
  stable and omit progress and presentation formatting from that stream.
- Use conventional exit codes for invalid syntax and execution failures.
  Define whether a reported finding changes the exit code. For diagnostic
  commands, distinguish a completed measurement with an unhealthy result
  from a failed measurement.
- Validate input before side effects. Keep read-only operations read-only.
  For state changes, make the affected resources clear and support the
  appropriate confirmation, preview, or recovery mechanism. Bound waits and
  cleanup, handle interruption, and respect existing authorization.
- Prefer existing dependencies and native facilities. Detect optional tools
  and report unavailable capabilities. Avoid a dependency or setup step that
  adds no useful capability to the requested workflow.

## Delivery

For a design-only request, return a specification sized to the task. Include
usage, arguments, defaults, behaviors and example invocations. Add output
schemas, configuration precedence, compatibility or destructive-operation
rules when the interface needs them. Use a full command tree and contract for
larger tools or public APIs.

For an implementation request, carry these decisions into the working command,
help and required documentation. Verify the normal entry point with realistic
inputs, invalid or missing inputs, dependency and operation failures, and any
state changes. Use deterministic fixtures for platform-specific input where
necessary. Run a live smoke test when possible. Follow the project's deployment
procedure so the user can invoke the command in their normal environment.

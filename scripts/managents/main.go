// managents manages the shared agent configuration: .agents is the source of truth for AGENTS.md and skills.
package main

import (
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
)

const usage = `Manage the shared agent configuration: .agents is the source of truth for AGENTS.md and skills.

Usage:
  managents setup [--dry-run] [--force]                link every agent to .agents (and managents itself into ~/.local/bin)
  managents check                                      exit 1 when something is not linked
  managents status [--json]                            entry files, docs and skills per agent
  managents skills ls [--json]                         every skill with its scope: global, an agent, or disabled
  managents skills promote NAME global [--from AGENT]  make an agent's skill global (shared by every agent)
  managents skills rm NAME                             delete a skill everywhere (backed up first)
  managents skills disable NAME                        hide a global skill from every agent, keeping it in .agents
  managents skills enable NAME                         bring a disabled skill back

Every command that writes takes --dry-run; setup and promote also take --force, which backs up a conflicting
file and replaces it. Output goes to stdout and errors to stderr. Nothing prompts, and a replaced file is
backed up first.

Exit codes: 0 done or nothing to do, 1 conflict or error, 2 usage error.
`

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr, newAppFromEnvironment))
}

type command struct {
	name   string
	flags  *flag.FlagSet
	dryRun *bool
	force  *bool
	asJSON *bool
	origin *string
}

// run executes one invocation. `load` builds the app only for commands that need it, so --help works anywhere.
func run(args []string, out, errw io.Writer, load func() (*App, error)) int {
	if len(args) == 0 {
		fmt.Fprint(errw, usage)
		return 2
	}
	if args[0] == "-h" || args[0] == "--help" || args[0] == "help" {
		fmt.Fprint(out, usage)
		return 0
	}
	name, rest := args[0], args[1:]
	verb := ""
	if name == "skills" {
		if len(rest) == 0 {
			return usageError(errw, "skills needs a verb: ls, promote, rm, disable or enable")
		}
		verb, rest = rest[0], rest[1:]
	}
	c := newCommand(name, verb)
	if c == nil {
		return usageError(errw, fmt.Sprintf("unknown command %q", strings.TrimSpace(name+" "+verb)))
	}
	positional, err := parseInterspersed(c.flags, rest)
	if errors.Is(err, flag.ErrHelp) {
		fmt.Fprint(out, usage)
		return 0
	}
	if err != nil {
		return usageError(errw, err.Error())
	}
	if message := checkArguments(name, verb, positional); message != "" {
		return usageError(errw, message)
	}
	app, err := load()
	if err != nil {
		fmt.Fprintln(errw, err)
		return 1
	}
	app.Out, app.Err = out, errw
	return execute(app, c, positional)
}

func newCommand(name, verb string) *command {
	c := &command{name: strings.TrimSpace(name + " " + verb)}
	c.flags = flag.NewFlagSet(c.name, flag.ContinueOnError)
	c.flags.SetOutput(io.Discard)
	switch c.name {
	case "setup":
		c.dryRun = c.flags.Bool("dry-run", false, "")
		c.force = c.flags.Bool("force", false, "")
	case "check":
	case "status", "skills ls":
		c.asJSON = c.flags.Bool("json", false, "")
	case "skills promote":
		c.dryRun = c.flags.Bool("dry-run", false, "")
		c.force = c.flags.Bool("force", false, "")
		c.origin = c.flags.String("from", "", "")
	case "skills rm", "skills disable":
		c.dryRun = c.flags.Bool("dry-run", false, "")
	case "skills enable":
		c.dryRun = c.flags.Bool("dry-run", false, "")
		c.force = c.flags.Bool("force", false, "")
	default:
		return nil
	}
	return c
}

// parseInterspersed accepts flags after positional arguments, as in `skills promote NAME global --dry-run`.
func parseInterspersed(flags *flag.FlagSet, args []string) ([]string, error) {
	var positional []string
	for {
		if err := flags.Parse(args); err != nil {
			return nil, err
		}
		args = flags.Args()
		if len(args) == 0 {
			return positional, nil
		}
		positional = append(positional, args[0])
		args = args[1:]
	}
}

func checkArguments(name, verb string, positional []string) string {
	switch name + " " + verb {
	case "skills promote":
		if len(positional) != 2 || positional[1] != "global" {
			return "usage: managents skills promote NAME global [--from AGENT]"
		}
	case "skills rm", "skills disable", "skills enable":
		if len(positional) != 1 {
			return fmt.Sprintf("usage: managents skills %s NAME", verb)
		}
	default:
		if len(positional) != 0 {
			return fmt.Sprintf("unexpected argument %q", positional[0])
		}
	}
	return ""
}

func usageError(errw io.Writer, message string) int {
	fmt.Fprintf(errw, "managents: %s\nRun `managents --help` for the syntax.\n", message)
	return 2
}

func boolValue(value *bool) bool { return value != nil && *value }

func execute(app *App, c *command, positional []string) int {
	dryRun, force := boolValue(c.dryRun), boolValue(c.force)
	switch c.name {
	case "status":
		report := app.status()
		if boolValue(c.asJSON) {
			return printJSON(app, report)
		}
		app.printStatus(report)
		return 0
	case "skills ls":
		rows := app.skillRows()
		if boolValue(c.asJSON) {
			return printJSON(app, rows)
		}
		app.printSkills(rows)
		return 0
	}
	var plan *Plan
	idle := "Nothing to do."
	switch c.name {
	case "setup":
		plan, idle = app.setupPlan(force, dryRun), "Already set up."
	case "check":
		plan, idle = app.setupPlan(false, true), "Everything is linked."
	case "skills promote":
		plan = app.promotePlan(positional[0], *c.origin, force, dryRun)
	case "skills rm":
		plan = app.rmPlan(positional[0], dryRun)
	case "skills disable":
		plan = app.disablePlan(positional[0], dryRun)
	case "skills enable":
		plan = app.enablePlan(positional[0], force, dryRun)
	}
	count, err := plan.run()
	if err != nil {
		fmt.Fprintln(app.Err, err)
		return 1
	}
	if c.name == "check" {
		if count > 0 {
			fmt.Fprintf(app.Err, "%s needed: run `managents setup` to apply them.\n", changes(count))
			return 1
		}
		fmt.Fprintln(app.Out, idle)
		return 0
	}
	if count == 0 {
		fmt.Fprintln(app.Out, idle)
		return 0
	}
	if plan.dryRun {
		fmt.Fprintf(app.Out, "Planned %s.\n", changes(count))
	} else {
		fmt.Fprintf(app.Out, "Applied %s.\n", changes(count))
	}
	return 0
}

func changes(count int) string {
	if count == 1 {
		return "1 change"
	}
	return fmt.Sprintf("%d changes", count)
}

func printJSON(app *App, value any) int {
	data, err := json.MarshalIndent(value, "", "  ")
	if err != nil {
		fmt.Fprintln(app.Err, err)
		return 1
	}
	fmt.Fprintln(app.Out, string(data))
	return 0
}

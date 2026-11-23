package main

import (
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

type Mode string

// How each agent reaches the shared source.
//
//	PerSkill:  one symlink per skill, so the provider can keep skills of its own beside them.
//	Directory: the whole skills directory is one symlink; the provider can hold no skill of its own.
//	Native:    the provider already reads ~/.agents/skills, so nothing is linked.
const (
	PerSkill  Mode = "per-skill"
	Directory Mode = "dir"
	Native    Mode = "native"
)

const emptyInstructions = "# Shared agent instructions\n"

type Provider struct {
	Name   string
	Entry  string
	Skills string // empty for Native
	Mode   Mode
}

type App struct {
	Root      string // the dotfiles repository
	Home      string
	Binary    string // this executable, linked into ~/.local/bin so that agents can call it by name
	State     string // $XDG_STATE_HOME, where replaced files are backed up
	Providers []Provider
	Out, Err  io.Writer
}

func newApp(root, binary, home string, getenv func(string) string) (*App, error) {
	codex, err := environmentPath(getenv, home, "CODEX_HOME", filepath.Join(home, ".codex"))
	if err != nil {
		return nil, err
	}
	claude, err := environmentPath(getenv, home, "CLAUDE_CONFIG_DIR", filepath.Join(home, ".claude"))
	if err != nil {
		return nil, err
	}
	config, err := environmentPath(getenv, home, "XDG_CONFIG_HOME", filepath.Join(home, ".config"))
	if err != nil {
		return nil, err
	}
	state, err := environmentPath(getenv, home, "XDG_STATE_HOME", filepath.Join(home, ".local/state"))
	if err != nil {
		return nil, err
	}
	return &App{
		Root:   resolve(root),
		Home:   home,
		Binary: binary,
		State:  state,
		Providers: []Provider{
			{"claude-code", filepath.Join(claude, "CLAUDE.md"), filepath.Join(claude, "skills"), PerSkill},
			{"codex", filepath.Join(codex, "AGENTS.md"), "", Native},
			{"opencode", filepath.Join(config, "opencode/AGENTS.md"), filepath.Join(config, "opencode/skills"), PerSkill},
		},
	}, nil
}

// newAppFromEnvironment finds the repository from the executable, which lives in <repo>/bin.
func newAppFromEnvironment() (*App, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return nil, err
	}
	executable, err := os.Executable()
	if err != nil {
		return nil, err
	}
	binary := resolve(executable)
	root := filepath.Dir(filepath.Dir(binary))
	if !isDir(filepath.Join(root, ".agents")) {
		return nil, fmt.Errorf("%s: no .agents directory in %s; run managents from <repository>/bin", binary, root)
	}
	return newApp(root, binary, home, os.Getenv)
}

func environmentPath(getenv func(string) string, home, name, fallback string) (string, error) {
	value := getenv(name)
	if value == "" {
		value = fallback
	}
	if value == "~" || strings.HasPrefix(value, "~/") {
		value = filepath.Join(home, value[1:])
	}
	if !filepath.IsAbs(value) {
		return "", fmt.Errorf("%s must be an absolute path: %s", name, value)
	}
	return value, nil
}

func (a *App) sourceDir() string   { return filepath.Join(a.Root, ".agents") }
func (a *App) skillsDir() string   { return filepath.Join(a.sourceDir(), "skills") }
func (a *App) disabledDir() string { return filepath.Join(a.sourceDir(), "skills-disabled") }
func (a *App) homeLink() string    { return filepath.Join(a.Home, ".agents") }

func (a *App) perSkillProviders() []Provider {
	var found []Provider
	for _, provider := range a.Providers {
		if provider.Mode == PerSkill {
			found = append(found, provider)
		}
	}
	return found
}

// isOurLink tells links into ~/.agents or the source from links someone else made.
func (a *App) isOurLink(path string) bool {
	if !isSymlink(path) {
		return false
	}
	pointer, err := os.Readlink(path)
	if err != nil {
		return false
	}
	return strings.HasPrefix(pointer, a.homeLink()) || strings.HasPrefix(pointer, a.sourceDir())
}

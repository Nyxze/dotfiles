package main

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type step struct {
	description string
	run         func() error
}

// Plan collects conflicts first, then applies every change, so a conflict writes nothing.
type Plan struct {
	app    *App
	force  bool
	dryRun bool
	errors []string
	steps  []step
	backup string
}

func (a *App) newPlan(force, dryRun bool) *Plan {
	return &Plan{app: a, force: force, dryRun: dryRun}
}

func (p *Plan) add(description string, run func() error) {
	p.steps = append(p.steps, step{description, run})
}

func (p *Plan) fail(format string, args ...any) {
	p.errors = append(p.errors, fmt.Sprintf(format, args...))
}

func (p *Plan) printf(format string, args ...any) {
	fmt.Fprintf(p.app.Out, format, args...)
}

// backupPath returns a fresh location for a file about to be replaced, numbered inside one folder per run.
func (p *Plan) backupPath(path string) (string, error) {
	if p.backup == "" {
		root := filepath.Join(p.app.State, "dotfiles", "agent-backups")
		if err := os.MkdirAll(root, 0o755); err != nil {
			return "", err
		}
		directory, err := os.MkdirTemp(root, "setup-"+time.Now().Format("20060102-150405")+"-")
		if err != nil {
			return "", err
		}
		p.backup = directory
	}
	entries, err := os.ReadDir(p.backup)
	if err != nil {
		return "", err
	}
	destination := filepath.Join(p.backup, strconv.Itoa(len(entries)), filepath.Base(path))
	if err := os.Mkdir(filepath.Dir(destination), 0o755); err != nil {
		return "", err
	}
	return destination, nil
}

func (p *Plan) moveAside(path string) error {
	destination, err := p.backupPath(path)
	if err != nil {
		return err
	}
	if err := movePath(path, destination); err != nil {
		return err
	}
	p.printf("Backed up %s to %s\n", path, destination)
	return nil
}

// link makes target a symlink to source, created as `via` when given, to go through ~/.agents.
// `content` is where the source's files are until they are adopted; it is what an existing real
// target is compared with.
func (p *Plan) link(target, source, via, content string) {
	if resolvesTo(target, source) {
		return
	}
	shown := via
	if shown == "" {
		shown = source
	}
	switch {
	case !exists(target):
		p.add(fmt.Sprintf("link %s -> %s", target, shown), func() error {
			return p.doLink(target, shown, false, false)
		})
	case isSymlink(target):
		was, _ := os.Readlink(target)
		p.add(fmt.Sprintf("relink %s -> %s (was %s)", target, shown, was), func() error {
			return p.doLink(target, shown, true, false)
		})
	default:
		compared := content
		if compared == "" {
			compared = source
		}
		if sameContent(target, compared) || p.force {
			p.add(fmt.Sprintf("back up and link %s -> %s", target, shown), func() error {
				return p.doLink(target, shown, false, true)
			})
		} else {
			p.fail("%s: exists with other content; merge it or use --force to back it up", target)
		}
	}
}

func (p *Plan) doLink(target, source string, replace, backup bool) error {
	if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
		return err
	}
	if replace {
		if err := os.Remove(target); err != nil {
			return err
		}
	}
	if backup {
		if err := p.moveAside(target); err != nil {
			return err
		}
	}
	if err := os.Symlink(source, target); err != nil {
		return err
	}
	p.printf("Linked %s -> %s\n", target, source)
	return nil
}

// unlink removes a link we made; a link is not content, so nothing is backed up.
func (p *Plan) unlink(path string) {
	p.add("remove link "+path, func() error {
		if err := os.Remove(path); err != nil {
			return err
		}
		p.printf("Removed %s\n", path)
		return nil
	})
}

// remove backs a folder up, then takes it out of its place.
func (p *Plan) remove(path string) {
	p.add("remove "+path+" (backed up first)", func() error {
		return p.moveAside(path)
	})
}

func (p *Plan) run() (int, error) {
	if len(p.errors) > 0 {
		return 0, errors.New(strings.Join(p.errors, "\n"))
	}
	for _, s := range p.steps {
		if p.dryRun {
			p.printf("Would %s\n", s.description)
			continue
		}
		if err := s.run(); err != nil {
			return 0, err
		}
	}
	return len(p.steps), nil
}

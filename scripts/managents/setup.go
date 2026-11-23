package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

// skillNames lists the skills of the source, plus those still waiting in `extra` to be adopted.
func (a *App) skillNames(extra string) map[string]string {
	names := map[string]string{}
	for _, directory := range []string{a.skillsDir(), extra} {
		if directory == "" || !isDir(directory) {
			continue
		}
		entries, err := os.ReadDir(directory)
		if err != nil {
			continue
		}
		for _, entry := range entries {
			path := filepath.Join(directory, entry.Name())
			if strings.HasPrefix(entry.Name(), ".") || !isDir(path) || !isFile(filepath.Join(path, "SKILL.md")) {
				continue
			}
			if _, taken := names[entry.Name()]; !taken {
				names[entry.Name()] = path
			}
		}
	}
	return names
}

// seedInstructions creates .agents/AGENTS.md from the first live entry file that holds content.
func (a *App) seedInstructions(plan *Plan) string {
	target := filepath.Join(a.sourceDir(), "AGENTS.md")
	if isFile(target) {
		return ""
	}
	seed, origin := emptyInstructions, ""
	for _, provider := range a.Providers {
		entry := provider.Entry
		if !isFile(entry) {
			continue
		}
		data, err := os.ReadFile(entry)
		if err != nil || strings.TrimSpace(string(data)) == "" || isUnder(resolve(entry), a.sourceDir()) {
			continue
		}
		seed, origin = string(data), entry
		break
	}
	description := "create " + target + " (empty template)"
	if origin != "" {
		description = fmt.Sprintf("create %s from %s", target, origin)
	}
	plan.add(description, func() error {
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(target, []byte(seed), 0o644); err != nil {
			return err
		}
		plan.printf("%s\n", strings.Replace(description, "create", "Created", 1))
		return nil
	})
	return origin
}

func (a *App) ensureSource(plan *Plan) string {
	skills := a.skillsDir()
	if !isDir(skills) {
		plan.add("create "+skills, func() error { return os.MkdirAll(skills, 0o755) })
	}
	return a.seedInstructions(plan)
}

type adoption struct{ item, target string }

// adoptionPairs maps what ~/.agents holds to where it goes in the source; skills are adopted one by one.
func (a *App) adoptionPairs(link string, children []os.DirEntry) ([]adoption, error) {
	var pairs []adoption
	for _, child := range children {
		item := filepath.Join(link, child.Name())
		destination := filepath.Join(a.sourceDir(), child.Name())
		if child.Name() == "skills" && child.IsDir() {
			skills, err := os.ReadDir(item)
			if err != nil {
				return nil, err
			}
			for _, skill := range skills {
				pairs = append(pairs, adoption{filepath.Join(item, skill.Name()), filepath.Join(destination, skill.Name())})
			}
			continue
		}
		pairs = append(pairs, adoption{item, destination})
	}
	return pairs, nil
}

// adopt replaces a real ~/.agents with a link to the source, keeping what it holds.
func (a *App) adopt(plan *Plan) {
	link, source := a.homeLink(), a.sourceDir()
	if resolvesTo(link, source) {
		return
	}
	if !exists(link) || isSymlink(link) {
		plan.add(fmt.Sprintf("link %s -> %s", link, source), func() error { return a.replaceLink(plan, link, source) })
		return
	}
	if !isDir(link) {
		plan.fail("%s: not a directory; move it away first", link)
		return
	}
	children, err := os.ReadDir(link)
	if err != nil {
		plan.fail("%s", err)
		return
	}
	pairs, err := a.adoptionPairs(link, children)
	if err != nil {
		plan.fail("%s", err)
		return
	}
	for _, pair := range pairs {
		if exists(pair.target) && !sameContent(pair.item, pair.target) {
			plan.fail("%s differs from %s; merge it manually", pair.item, pair.target)
		}
	}
	plan.add(fmt.Sprintf("adopt %s into %s and link it", link, source), func() error {
		backup, err := plan.backupPath(link)
		if err != nil {
			return err
		}
		if err := copyTree(link, backup); err != nil {
			return err
		}
		plan.printf("Backed up %s before adopting it\n", link)
		for _, pair := range pairs {
			if exists(pair.target) {
				continue
			}
			if err := os.MkdirAll(filepath.Dir(pair.target), 0o755); err != nil {
				return err
			}
			if err := movePath(pair.item, pair.target); err != nil {
				return err
			}
			plan.printf("Adopted %s -> %s\n", pair.item, pair.target)
		}
		if err := os.RemoveAll(link); err != nil {
			return err
		}
		return a.replaceLink(plan, link, source)
	})
}

func (a *App) replaceLink(plan *Plan, link, source string) error {
	if isSymlink(link) {
		if err := os.Remove(link); err != nil {
			return err
		}
	}
	if err := os.Symlink(source, link); err != nil {
		return err
	}
	plan.printf("Linked %s -> %s\n", link, source)
	return nil
}

// linkDocs points .agents/docs to the personal knowledge base, so that everything for agents is under ~/.agents.
func (a *App) linkDocs(plan *Plan) {
	origin := filepath.Join(a.Home, "work/docs")
	if isDir(origin) {
		plan.link(filepath.Join(a.sourceDir(), "docs"), origin, "", "")
	}
}

// linkCommand links ~/.local/bin/managents to this executable, so that agents can call it by name.
func (a *App) linkCommand(plan *Plan) {
	if isFile(a.Binary) {
		plan.link(filepath.Join(a.Home, ".local/bin/managents"), a.Binary, "", "")
	}
}

// linkEntries links each provider's instruction file. An entry file the source was seeded from is already
// preserved there, so it may be replaced.
func (a *App) linkEntries(plan *Plan, seededFrom string) {
	source := filepath.Join(a.sourceDir(), "AGENTS.md")
	via := filepath.Join(a.homeLink(), "AGENTS.md")
	for _, provider := range a.Providers {
		content := ""
		if seededFrom != "" && provider.Entry == seededFrom {
			content = seededFrom
		}
		plan.link(provider.Entry, source, via, content)
	}
}

func (a *App) linkSkills(plan *Plan, names map[string]string) {
	via := filepath.Join(a.homeLink(), "skills")
	for _, provider := range a.Providers {
		switch provider.Mode {
		case Native:
			continue
		case Directory:
			a.linkSkillDirectory(plan, provider.Skills, via, names)
			continue
		}
		for _, name := range sortedKeys(names) {
			plan.link(filepath.Join(provider.Skills, name), filepath.Join(a.skillsDir(), name), filepath.Join(via, name), names[name])
		}
		a.removeStale(plan, provider.Skills, names)
	}
}

func (a *App) linkSkillDirectory(plan *Plan, target, via string, names map[string]string) {
	skills := a.skillsDir()
	if resolvesTo(target, skills) {
		return
	}
	if isDir(target) && !isSymlink(target) {
		var blocking []string
		entries, _ := os.ReadDir(target)
		for _, entry := range entries {
			item := filepath.Join(target, entry.Name())
			shared := filepath.Join(skills, entry.Name())
			_, known := names[entry.Name()]
			if !(known && (resolvesTo(item, shared) || sameContent(item, shared))) {
				blocking = append(blocking, entry.Name())
			}
		}
		if len(blocking) > 0 && !plan.force {
			plan.fail("%s: holds skills of its own (%s); use per-skill mode for this provider, or --force to back the directory up",
				target, strings.Join(blocking, ", "))
			return
		}
		plan.add(fmt.Sprintf("back up %s and link it -> %s", target, via), func() error {
			if err := plan.moveAside(target); err != nil {
				return err
			}
			if err := os.Symlink(via, target); err != nil {
				return err
			}
			plan.printf("Linked %s -> %s\n", target, via)
			return nil
		})
		return
	}
	plan.link(target, skills, via, "")
}

// removeStale removes only links into ~/.agents or the source that point at a skill that is gone.
func (a *App) removeStale(plan *Plan, directory string, names map[string]string) {
	if !isDir(directory) {
		return
	}
	entries, _ := os.ReadDir(directory)
	for _, entry := range entries {
		item := filepath.Join(directory, entry.Name())
		if _, known := names[entry.Name()]; known || !a.isOurLink(item) {
			continue
		}
		plan.unlink(item)
	}
}

func (a *App) setupPlan(force, dryRun bool) *Plan {
	plan := a.newPlan(force, dryRun)
	seededFrom := a.ensureSource(plan)
	a.adopt(plan)
	pending := ""
	if !isSymlink(a.homeLink()) {
		pending = filepath.Join(a.homeLink(), "skills")
	}
	names := a.skillNames(pending)
	a.linkEntries(plan, seededFrom)
	a.linkDocs(plan)
	a.linkSkills(plan, names)
	a.linkCommand(plan)
	return plan
}

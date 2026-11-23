package main

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

type ProviderStatus struct {
	Mode      Mode     `json:"mode"`
	Entry     string   `json:"entry"`
	Skills    any      `json:"skills"` // name -> state for per-skill, one state for dir, empty for native
	OwnSkills []string `json:"own_skills"`
}

type Report struct {
	Source         string                     `json:"source"`
	HomeLink       string                     `json:"home_link"`
	Docs           string                     `json:"docs"`
	Providers      map[string]*ProviderStatus `json:"providers"`
	SharedSkills   []string                   `json:"shared_skills"`
	DisabledSkills []string                   `json:"disabled_skills"`
}

type SkillRow struct {
	Name      string            `json:"name"`
	Scope     string            `json:"scope"`
	Providers map[string]string `json:"providers"`
}

func linkState(target, source string) string {
	switch {
	case resolvesTo(target, source):
		return "linked"
	case !exists(target):
		return "missing"
	case isSymlink(target):
		return "other-link"
	case sameContent(target, source):
		return "copy"
	}
	return "differs"
}

// skillFolders lists the skill folders of a directory: the ones with a SKILL.md, hidden ones left out.
func skillFolders(directory string) []string {
	var names []string
	entries, _ := os.ReadDir(directory)
	for _, entry := range entries {
		path := filepath.Join(directory, entry.Name())
		if !strings.HasPrefix(entry.Name(), ".") && isDir(path) && isFile(filepath.Join(path, "SKILL.md")) {
			names = append(names, entry.Name())
		}
	}
	return names
}

// status reports what is shared and how each provider sees it.
func (a *App) status() *Report {
	shared := a.skillNames("")
	docsOrigin := filepath.Join(a.Home, "work/docs")
	docs := "none"
	if isDir(docsOrigin) {
		docs = linkState(filepath.Join(a.sourceDir(), "docs"), docsOrigin)
	}
	report := &Report{
		Source:         a.sourceDir(),
		HomeLink:       linkState(a.homeLink(), a.sourceDir()),
		Docs:           docs,
		Providers:      map[string]*ProviderStatus{},
		SharedSkills:   sortedKeys(shared),
		DisabledSkills: append([]string{}, skillFolders(a.disabledDir())...),
	}
	for _, provider := range a.Providers {
		info := &ProviderStatus{
			Mode:      provider.Mode,
			Entry:     linkState(provider.Entry, filepath.Join(a.sourceDir(), "AGENTS.md")),
			Skills:    map[string]string{},
			OwnSkills: []string{},
		}
		switch provider.Mode {
		case PerSkill:
			states := map[string]string{}
			for _, name := range report.SharedSkills {
				states[name] = linkState(filepath.Join(provider.Skills, name), filepath.Join(a.skillsDir(), name))
			}
			info.Skills = states
			info.OwnSkills = a.ownSkills(provider, shared)
		case Directory:
			info.Skills = linkState(provider.Skills, a.skillsDir())
		}
		report.Providers[provider.Name] = info
	}
	return report
}

// ownSkills lists the real skill folders a provider holds beside the shared links.
func (a *App) ownSkills(provider Provider, shared map[string]string) []string {
	own := []string{}
	entries, _ := os.ReadDir(provider.Skills)
	for _, entry := range entries {
		path := filepath.Join(provider.Skills, entry.Name())
		_, isShared := shared[entry.Name()]
		if !isShared && isDir(path) && !isSymlink(path) && isFile(filepath.Join(path, "SKILL.md")) {
			own = append(own, entry.Name())
		}
	}
	return own
}

// skillRows lists every skill with its scope: global, the provider that owns it, or disabled.
func (a *App) skillRows() []SkillRow {
	report := a.status()
	rows := []SkillRow{}
	for _, name := range report.SharedSkills {
		states := map[string]string{}
		for _, provider := range a.Providers {
			info := report.Providers[provider.Name]
			switch skills := info.Skills.(type) {
			case map[string]string:
				if provider.Mode == Native {
					states[provider.Name] = string(Native)
				} else if state, ok := skills[name]; ok {
					states[provider.Name] = state
				} else {
					states[provider.Name] = "-"
				}
			case string:
				states[provider.Name] = skills
			}
		}
		rows = append(rows, SkillRow{name, "global", states})
	}
	for _, provider := range a.Providers {
		for _, name := range report.Providers[provider.Name].OwnSkills {
			rows = append(rows, SkillRow{name, provider.Name, map[string]string{provider.Name: "own"}})
		}
	}
	for _, name := range report.DisabledSkills {
		rows = append(rows, SkillRow{name, "disabled", map[string]string{}})
	}
	return rows
}

func (a *App) printSkills(rows []SkillRow) {
	width := 4
	for _, row := range rows {
		width = max(width, len(row.Name))
	}
	for _, row := range rows {
		var states []string
		for _, provider := range a.Providers {
			if state, ok := row.Providers[provider.Name]; ok {
				states = append(states, provider.Name+"="+state)
			}
		}
		line := fmt.Sprintf("%-*s  %-12s  %s", width, row.Name, row.Scope, strings.Join(states, " "))
		fmt.Fprintln(a.Out, strings.TrimRight(line, " "))
	}
}

func (a *App) printStatus(report *Report) {
	fmt.Fprintf(a.Out, "source: %s  (~/.agents: %s, docs: %s)\n", report.Source, report.HomeLink, report.Docs)
	fmt.Fprintf(a.Out, "shared skills: %d\n", len(report.SharedSkills))
	if len(report.DisabledSkills) > 0 {
		fmt.Fprintf(a.Out, "disabled skills: %s\n", strings.Join(report.DisabledSkills, ", "))
	}
	for _, provider := range a.Providers {
		info := report.Providers[provider.Name]
		fmt.Fprintf(a.Out, "%s [%s]: entry %s\n", provider.Name, info.Mode, info.Entry)
		switch skills := info.Skills.(type) {
		case map[string]string:
			byState := map[string][]string{}
			for _, name := range sortedKeys(skills) {
				byState[skills[name]] = append(byState[skills[name]], name)
			}
			states := sortedKeys(byState)
			sort.Strings(states)
			for _, state := range states {
				line := fmt.Sprintf("  %s: %d", state, len(byState[state]))
				if state != "linked" {
					line += " (" + strings.Join(byState[state], ", ") + ")"
				}
				fmt.Fprintln(a.Out, line)
			}
		case string:
			fmt.Fprintf(a.Out, "  skills directory: %s\n", skills)
		}
		if len(info.OwnSkills) > 0 {
			fmt.Fprintf(a.Out, "  own skills: %s\n", strings.Join(info.OwnSkills, ", "))
		}
	}
}

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

func validSkillName(plan *Plan, name string) bool {
	if name == "" || strings.Contains(name, "/") || strings.HasPrefix(name, ".") {
		plan.fail("%s: not a skill name", name)
		return false
	}
	return true
}

type ownedCopy struct{ owner, path string }

// ownedCopies finds the real skill folders named `name` that providers hold themselves.
func (a *App) ownedCopies(name string) []ownedCopy {
	var found []ownedCopy
	for _, provider := range a.perSkillProviders() {
		path := filepath.Join(provider.Skills, name)
		if isDir(path) && !isSymlink(path) && isFile(filepath.Join(path, "SKILL.md")) {
			found = append(found, ownedCopy{provider.Name, path})
		}
	}
	return found
}

func owners(copies []ownedCopy) string {
	var names []string
	for _, c := range copies {
		names = append(names, c.owner)
	}
	return strings.Join(names, ", ")
}

func providerNames(providers []Provider) string {
	var names []string
	for _, provider := range providers {
		names = append(names, provider.Name)
	}
	return strings.Join(names, ", ")
}

// promotePlan makes a skill a provider holds as a real folder global, and links every provider to it.
func (a *App) promotePlan(name, origin string, force, dryRun bool) *Plan {
	plan := a.newPlan(force, dryRun)
	if !resolvesTo(a.homeLink(), a.sourceDir()) {
		plan.fail("%s does not link to %s: run setup first", a.homeLink(), a.sourceDir())
		return plan
	}
	perSkill := a.perSkillProviders()
	if origin != "" && !strings.Contains(", "+providerNames(perSkill)+",", ", "+origin+",") {
		plan.fail("--from: %s has no per-skill directory; choose one of %s", origin, providerNames(perSkill))
		return plan
	}
	if !validSkillName(plan, name) {
		return plan
	}
	via := filepath.Join(a.homeLink(), "skills")
	shared := filepath.Join(a.skillsDir(), name)
	origins := a.ownedCopies(name)
	chosen := ""
	if exists(shared) {
		var differing []ownedCopy
		for _, c := range origins {
			if !sameContent(c.path, shared) {
				differing = append(differing, c)
			}
		}
		if len(differing) > 0 {
			plan.fail("%s: %s differ from the shared skill; remove or merge them first", name, owners(differing))
			return plan
		}
	} else {
		var candidates []ownedCopy
		for _, c := range origins {
			if origin == "" || c.owner == origin {
				candidates = append(candidates, c)
			}
		}
		if len(candidates) == 0 {
			plan.fail("%s: no skill folder with a SKILL.md in %s", name, providerNames(perSkill))
			return plan
		}
		for _, c := range candidates {
			if !sameContent(c.path, candidates[0].path) {
				plan.fail("%s: the copies in %s differ; choose one with --from", name, owners(candidates))
				return plan
			}
		}
		chosen = candidates[0].path
		plan.add(fmt.Sprintf("move %s -> %s", chosen, shared), func() error {
			backup, err := plan.backupPath(chosen)
			if err != nil {
				return err
			}
			if err := copyTree(chosen, backup); err != nil {
				return err
			}
			if err := movePath(chosen, shared); err != nil {
				return err
			}
			plan.printf("Moved %s -> %s\n", chosen, shared)
			return nil
		})
	}
	for _, provider := range perSkill {
		target := filepath.Join(provider.Skills, name)
		if chosen != "" && target == chosen {
			plan.add(fmt.Sprintf("link %s -> %s", target, filepath.Join(via, name)), func() error {
				return plan.doLink(target, filepath.Join(via, name), false, false)
			})
			continue
		}
		content := chosen
		if content == "" {
			content = shared
		}
		plan.link(target, shared, filepath.Join(via, name), content)
	}
	return plan
}

// providerLinks lists the links of every per-skill provider to `name` that this tool made.
func (a *App) providerLinks(name string) []string {
	var links []string
	for _, provider := range a.perSkillProviders() {
		path := filepath.Join(provider.Skills, name)
		if a.isOurLink(path) {
			links = append(links, path)
		}
	}
	return links
}

// rmPlan deletes a skill everywhere: shared, disabled, and the copies providers hold. Everything is backed up.
func (a *App) rmPlan(name string, dryRun bool) *Plan {
	plan := a.newPlan(false, dryRun)
	if !validSkillName(plan, name) {
		return plan
	}
	var folders []string
	for _, path := range []string{filepath.Join(a.skillsDir(), name), filepath.Join(a.disabledDir(), name)} {
		if exists(path) {
			folders = append(folders, path)
		}
	}
	for _, c := range a.ownedCopies(name) {
		folders = append(folders, c.path)
	}
	links := a.providerLinks(name)
	if len(folders) == 0 && len(links) == 0 {
		plan.fail("%s: no such skill", name)
		return plan
	}
	for _, link := range links {
		plan.unlink(link)
	}
	for _, folder := range folders {
		plan.remove(folder)
	}
	return plan
}

// disablePlan moves a shared skill out of skills/, so that no agent sees it, and keeps it in the repository.
func (a *App) disablePlan(name string, dryRun bool) *Plan {
	plan := a.newPlan(false, dryRun)
	if !validSkillName(plan, name) {
		return plan
	}
	shared, disabled := filepath.Join(a.skillsDir(), name), filepath.Join(a.disabledDir(), name)
	if !isDir(shared) {
		if exists(disabled) {
			return plan
		}
		if copies := a.ownedCopies(name); len(copies) > 0 {
			plan.fail("%s: owned by %s, not shared; use `skills rm` to delete it", name, owners(copies))
			return plan
		}
		plan.fail("%s: no such shared skill", name)
		return plan
	}
	if exists(disabled) {
		plan.fail("%s: already exists in %s; remove one of them first", name, a.disabledDir())
		return plan
	}
	for _, link := range a.providerLinks(name) {
		plan.unlink(link)
	}
	plan.add(fmt.Sprintf("move %s -> %s", shared, disabled), func() error {
		if err := os.MkdirAll(a.disabledDir(), 0o755); err != nil {
			return err
		}
		if err := movePath(shared, disabled); err != nil {
			return err
		}
		plan.printf("Disabled %s\n", name)
		return nil
	})
	return plan
}

// enablePlan moves a disabled skill back into skills/ and links every agent to it.
func (a *App) enablePlan(name string, force, dryRun bool) *Plan {
	plan := a.newPlan(force, dryRun)
	if !validSkillName(plan, name) {
		return plan
	}
	shared, disabled := filepath.Join(a.skillsDir(), name), filepath.Join(a.disabledDir(), name)
	if !isDir(disabled) {
		if isDir(shared) {
			return plan
		}
		plan.fail("%s: no such disabled skill", name)
		return plan
	}
	if exists(shared) {
		plan.fail("%s: already exists in %s; remove one of them first", name, a.skillsDir())
		return plan
	}
	if !resolvesTo(a.homeLink(), a.sourceDir()) {
		plan.fail("%s does not link to %s: run setup first", a.homeLink(), a.sourceDir())
		return plan
	}
	plan.add(fmt.Sprintf("move %s -> %s", disabled, shared), func() error {
		if err := movePath(disabled, shared); err != nil {
			return err
		}
		plan.printf("Enabled %s\n", name)
		return nil
	})
	via := filepath.Join(a.homeLink(), "skills")
	for _, provider := range a.perSkillProviders() {
		plan.link(filepath.Join(provider.Skills, name), shared, filepath.Join(via, name), disabled)
	}
	return plan
}

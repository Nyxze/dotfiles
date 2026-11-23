package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestCreatesTheSourceAndLinksEveryProvider(t *testing.T) {
	f := newFixture(t)
	f.ok()
	truth(t, isFile(filepath.Join(f.source, "AGENTS.md")), "AGENTS.md missing")
	truth(t, isDir(filepath.Join(f.source, "skills")), "skills missing")
	equal(t, f.source, resolve(filepath.Join(f.home, ".agents")))
	for _, provider := range f.app.Providers {
		equal(t, filepath.Join(f.source, "AGENTS.md"), resolve(provider.Entry))
		equal(t, filepath.Join(f.home, ".agents/AGENTS.md"), readlink(t, provider.Entry))
	}
}

func TestSecondRunChangesNothingAndCheckPasses(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sample")
	f.ok()
	f.contains(f.ok(), "Already set up")
	f.contains(f.ok("check"), "Everything is linked")
}

func TestCheckFailsUntilSetupRan(t *testing.T) {
	f := newFixture(t)
	f.fails("check")
	truth(t, !exists(filepath.Join(f.home, ".agents")), "check wrote ~/.agents")
}

func TestDryRunWritesNothing(t *testing.T) {
	f := newFixture(t)
	existing := filepath.Join(f.home, ".agents/skills")
	writeSkill(t, existing, "sample")
	f.ok("--dry-run", "--force")
	entries, _ := os.ReadDir(f.repo)
	equal(t, 0, len(entries))
	truth(t, isDir(existing) && !isSymlink(existing), "~/.agents/skills changed")
}

func TestInstructionsAreSeededFromALiveEntryFile(t *testing.T) {
	f := newFixture(t)
	write(t, f.claude.Entry, "# My rules\n")
	f.ok()
	equal(t, "# My rules\n", read(t, filepath.Join(f.source, "AGENTS.md")))
	equal(t, filepath.Join(f.source, "AGENTS.md"), resolve(f.claude.Entry))
}

func TestARealAgentsDirectoryIsAdoptedAndBackedUp(t *testing.T) {
	f := newFixture(t)
	existing := filepath.Join(f.home, ".agents")
	writeSkill(t, filepath.Join(existing, "skills"), "installed-by-cli", "Third party.")
	write(t, filepath.Join(existing, ".skill-lock.json"), "{\"version\": 3}\n")
	f.ok()
	truth(t, isFile(filepath.Join(f.source, "skills/installed-by-cli/SKILL.md")), "skill not adopted")
	equal(t, "{\"version\": 3}\n", read(t, filepath.Join(f.source, ".skill-lock.json")))
	equal(t, f.source, resolve(existing))
	link := filepath.Join(f.claude.Skills, "installed-by-cli")
	equal(t, filepath.Join(f.source, "skills/installed-by-cli"), resolve(link))
	equal(t, filepath.Join(f.home, ".agents/skills/installed-by-cli"), readlink(t, link))
	equal(t, 1, len(f.backups("setup-*/0/.agents/skills/installed-by-cli")))
}

func TestAdoptionMergesIntoASourceThatAlreadyHasSkills(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "managents")
	writeSkill(t, filepath.Join(f.home, ".agents/skills"), "installed-by-cli")
	f.ok()
	truth(t, isFile(filepath.Join(f.source, "skills/managents/SKILL.md")), "source skill lost")
	truth(t, isFile(filepath.Join(f.source, "skills/installed-by-cli/SKILL.md")), "skill not adopted")
	entries, _ := os.ReadDir(f.claude.Skills)
	equal(t, 2, len(entries))
}

func TestAdoptionRefusesASkillThatDiffersFromTheSource(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sample", "Source version.")
	writeSkill(t, filepath.Join(f.home, ".agents/skills"), "sample", "Other version.")
	f.contains(f.fails(), "differs")
	truth(t, isDir(filepath.Join(f.home, ".agents")) && !isSymlink(filepath.Join(f.home, ".agents")), "~/.agents changed")
}

func TestAProviderCopyIdenticalToTheSourceBecomesALink(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sample")
	writeSkill(t, f.claude.Skills, "sample")
	f.ok()
	truth(t, isSymlink(filepath.Join(f.claude.Skills, "sample")), "copy not replaced by a link")
}

func TestAProviderSkillOfItsOwnIsLeftAlone(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "shared")
	own := writeSkill(t, f.claude.Skills, "claude-only")
	f.ok()
	truth(t, !isSymlink(own), "own skill replaced")
	truth(t, isSymlink(filepath.Join(f.claude.Skills, "shared")), "shared skill not linked")
	truth(t, !exists(filepath.Join(filepath.Dir(f.codex.Entry), "skills")), "codex got a skills directory")
}

func TestAConflictingFileStopsEverythingBeforeAnyWrite(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sample")
	write(t, f.claude.Entry, "claude rules\n")
	write(t, f.opencode.Entry, "other rules\n")
	f.contains(f.fails(), "--force")
	truth(t, !exists(filepath.Join(f.home, ".agents")), "~/.agents was created")
	truth(t, !isSymlink(f.claude.Entry), "entry was linked")
}

func TestForceBacksUpTheConflictingFile(t *testing.T) {
	f := newFixture(t)
	write(t, f.opencode.Entry, "other rules\n")
	f.ok("--force")
	truth(t, isSymlink(f.opencode.Entry), "entry not linked")
	saved := f.backups("setup-*/*/AGENTS.md")
	equal(t, 1, len(saved))
	equal(t, "other rules\n", read(t, saved[0]))
}

func TestDocsLinkToTheKnowledgeBaseWhenItExists(t *testing.T) {
	f := newFixture(t)
	f.ok()
	truth(t, !exists(filepath.Join(f.source, "docs")), "docs linked without a knowledge base")
	knowledge := filepath.Join(f.home, "work/docs")
	write(t, filepath.Join(knowledge, "index.md"), "# Docs\n")
	f.ok()
	equal(t, knowledge, resolve(filepath.Join(f.source, "docs")))
	equal(t, "# Docs\n", read(t, filepath.Join(f.home, ".agents/docs/index.md")))
	f.contains(f.ok(), "Already set up")
}

func TestARealDocsDirectoryInTheSourceIsNotReplaced(t *testing.T) {
	f := newFixture(t)
	mkdir(t, filepath.Join(f.home, "work/docs"))
	write(t, filepath.Join(f.source, "docs/notes.md"), "mine\n")
	f.contains(f.fails(), "docs")
}

func TestSetupLinksTheCommandIntoLocalBin(t *testing.T) {
	f := newFixture(t)
	write(t, f.app.Binary, "binary")
	f.ok()
	equal(t, f.app.Binary, resolve(filepath.Join(f.home, ".local/bin/managents")))
	f.ok("check")
}

func TestAStaleLinkIntoTheSourceIsRemovedButOtherLinksStay(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "kept")
	f.ok()
	gone := filepath.Join(f.claude.Skills, "gone")
	foreign := filepath.Join(f.claude.Skills, "foreign")
	elsewhere := filepath.Join(f.dir, "elsewhere")
	mkdir(t, elsewhere)
	os.Symlink(filepath.Join(f.home, ".agents/skills/gone"), gone)
	os.Symlink(elsewhere, foreign)
	f.ok()
	truth(t, !isSymlink(gone), "stale link kept")
	truth(t, isSymlink(foreign), "foreign link removed")
}

func (f *fixture) directoryMode() {
	f.app.Providers[2].Mode = Directory
	f.opencode = f.app.Providers[2]
}

func TestDirectoryModeLinksTheWholeSkillsDirectory(t *testing.T) {
	f := newFixture(t)
	f.directoryMode()
	writeSkill(t, filepath.Join(f.source, "skills"), "sample")
	f.ok()
	equal(t, filepath.Join(f.home, ".agents/skills"), readlink(t, f.opencode.Skills))
	f.ok("check")
}

func TestDirectoryModeRefusesAProviderThatHasSkillsOfItsOwn(t *testing.T) {
	f := newFixture(t)
	f.directoryMode()
	writeSkill(t, filepath.Join(f.source, "skills"), "shared")
	writeSkill(t, f.opencode.Skills, "own")
	f.contains(f.fails(), "own")
	truth(t, !isSymlink(f.opencode.Skills), "directory was linked")
}

func TestDirectoryModeReplacesAnIdenticalDirectory(t *testing.T) {
	f := newFixture(t)
	f.directoryMode()
	writeSkill(t, filepath.Join(f.source, "skills"), "shared")
	writeSkill(t, f.opencode.Skills, "shared")
	f.ok()
	truth(t, isSymlink(f.opencode.Skills), "directory not linked")
}

func TestEnvironmentPathsMustBeAbsolute(t *testing.T) {
	_, err := newApp("/repo", "/repo/bin/managents", "/home/me", func(name string) string {
		if name == "CODEX_HOME" {
			return "relative/dir"
		}
		return ""
	})
	truth(t, err != nil, "relative CODEX_HOME accepted")
}

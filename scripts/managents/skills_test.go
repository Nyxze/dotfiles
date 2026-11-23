package main

import (
	"path/filepath"
	"regexp"
	"testing"
)

func (f *fixture) adoptSetup() {
	f.ok() // ~/.agents must be linked first
	truth(f.t, isSymlink(filepath.Join(f.home, ".agents")), "~/.agents not linked")
}

func TestPromoteMovesAProviderSkillAndLinksEveryProvider(t *testing.T) {
	f := newFixture(t)
	f.adoptSetup()
	writeSkill(t, f.claude.Skills, "gh")
	writeSkill(t, f.opencode.Skills, "gh")
	f.ok("skills", "promote", "gh", "global")
	truth(t, isFile(filepath.Join(f.source, "skills/gh/SKILL.md")), "skill not moved")
	for _, provider := range []Provider{f.claude, f.opencode} {
		equal(t, filepath.Join(f.home, ".agents/skills/gh"), readlink(t, filepath.Join(provider.Skills, "gh")))
	}
	truth(t, len(f.backups("setup-*/*/gh/SKILL.md")) >= 1, "no backup")
	f.ok("check")
}

func TestPromoteLinksAProviderThatHasNoCopy(t *testing.T) {
	f := newFixture(t)
	f.adoptSetup()
	writeSkill(t, f.claude.Skills, "gh")
	f.ok("skills", "promote", "gh", "global")
	truth(t, isSymlink(filepath.Join(f.opencode.Skills, "gh")), "opencode not linked")
}

func TestPromoteNeedsSetupFirst(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, f.claude.Skills, "gh")
	f.contains(f.fails("skills", "promote", "gh", "global"), "run setup first")
	truth(t, isDir(filepath.Join(f.claude.Skills, "gh")) && !isSymlink(filepath.Join(f.claude.Skills, "gh")), "skill changed")
}

func TestPromoteRefusesCopiesThatDifferUnlessOneIsChosen(t *testing.T) {
	f := newFixture(t)
	f.adoptSetup()
	writeSkill(t, f.claude.Skills, "gh", "claude version")
	writeSkill(t, f.opencode.Skills, "gh", "opencode version")
	f.contains(f.fails("skills", "promote", "gh", "global"), "--from")
	truth(t, !exists(filepath.Join(f.source, "skills/gh")), "skill moved anyway")
	f.ok("skills", "promote", "gh", "global", "--from", "claude-code", "--force")
	f.contains(read(t, filepath.Join(f.source, "skills/gh/SKILL.md")), "claude version")
	truth(t, isSymlink(filepath.Join(f.opencode.Skills, "gh")), "opencode not linked")
}

func TestPromoteRefusesAnUnknownSkillAndABadName(t *testing.T) {
	f := newFixture(t)
	f.adoptSetup()
	f.contains(f.fails("skills", "promote", "nothing", "global"), "no skill folder")
	f.contains(f.fails("skills", "promote", "../x", "global"), "not a skill name")
	f.contains(f.fails("skills", "promote", "gh", "global", "--from", "codex"), "no per-skill directory")
}

func TestPromoteDryRunWritesNothing(t *testing.T) {
	f := newFixture(t)
	f.adoptSetup()
	writeSkill(t, f.claude.Skills, "gh")
	f.ok("skills", "promote", "gh", "global", "--dry-run")
	truth(t, !exists(filepath.Join(f.source, "skills/gh")), "skill moved")
	truth(t, !isSymlink(filepath.Join(f.claude.Skills, "gh")), "skill linked")
}

func TestUsageErrorsExitWithTwo(t *testing.T) {
	f := newFixture(t)
	for _, args := range [][]string{
		{"skills", "promote", "gh", "claude-code"}, {"skills", "promote", "gh"}, {"skills"}, {"status", "gh"},
		{"skills", "rm"}, {"skills", "disable", "a", "b"}, {"skills", "bogus"}, {"bogus"}, {"setup", "--nope"},
	} {
		f.do(2, args...)
	}
	equal(t, 2, run(nil, f.out, f.out, nil))
	f.contains(f.ok("--help"), "Usage:")
	f.contains(f.ok("skills", "rm", "--help"), "Usage:")
}

func TestStatusReportsSharedAndProviderOwnedSkillsAsJSON(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "shared")
	writeSkill(t, f.claude.Skills, "claude-only")
	f.ok()
	var report struct {
		HomeLink     string   `json:"home_link"`
		SharedSkills []string `json:"shared_skills"`
		Providers    map[string]struct {
			Mode      string            `json:"mode"`
			Skills    map[string]string `json:"skills"`
			OwnSkills []string          `json:"own_skills"`
		} `json:"providers"`
	}
	f.json(f.ok("status", "--json"), &report)
	equal(t, "linked", report.HomeLink)
	equal(t, 1, len(report.SharedSkills))
	equal(t, "shared", report.SharedSkills[0])
	claude := report.Providers["claude-code"]
	equal(t, "linked", claude.Skills["shared"])
	equal(t, "claude-only", claude.OwnSkills[0])
	equal(t, "native", report.Providers["codex"].Mode)
	f.contains(f.ok("status"), "own skills: claude-only")
}

func TestStatusBeforeSetupShowsWhatIsMissing(t *testing.T) {
	f := newFixture(t)
	var report struct {
		HomeLink  string `json:"home_link"`
		Providers map[string]struct {
			Entry string `json:"entry"`
		} `json:"providers"`
	}
	f.json(f.ok("status", "--json"), &report)
	equal(t, "missing", report.HomeLink)
	equal(t, "missing", report.Providers["claude-code"].Entry)
}

func TestLsShowsTheScopeOfEverySkill(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "shared")
	writeSkill(t, f.claude.Skills, "claude-only")
	f.ok()
	var rows []SkillRow
	f.json(f.ok("skills", "ls", "--json"), &rows)
	byName := map[string]SkillRow{}
	for _, row := range rows {
		byName[row.Name] = row
	}
	equal(t, "global", byName["shared"].Scope)
	equal(t, "linked", byName["shared"].Providers["claude-code"])
	equal(t, "native", byName["shared"].Providers["codex"])
	equal(t, "claude-code", byName["claude-only"].Scope)
	equal(t, "own", byName["claude-only"].Providers["claude-code"])
	truth(t, regexp.MustCompile(`claude-only\s+claude-code\s+claude-code=own`).MatchString(f.ok("skills", "ls")), "text listing")
}

func TestRmDeletesASharedSkillAndItsLinksAndBacksItUp(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "doomed")
	writeSkill(t, filepath.Join(f.source, "skills"), "kept")
	f.ok()
	f.ok("skills", "rm", "doomed")
	truth(t, !exists(filepath.Join(f.source, "skills/doomed")), "skill kept")
	for _, provider := range []Provider{f.claude, f.opencode} {
		truth(t, !exists(filepath.Join(provider.Skills, "doomed")), "link kept")
		truth(t, isSymlink(filepath.Join(provider.Skills, "kept")), "other link removed")
	}
	equal(t, 1, len(f.backups("setup-*/*/doomed/SKILL.md")))
	f.ok("check")
}

func TestRmDeletesAnAgentOwnedSkill(t *testing.T) {
	f := newFixture(t)
	f.ok()
	writeSkill(t, f.claude.Skills, "claude-only")
	f.ok("skills", "rm", "claude-only")
	truth(t, !exists(filepath.Join(f.claude.Skills, "claude-only")), "skill kept")
	equal(t, 1, len(f.backups("setup-*/*/claude-only/SKILL.md")))
}

func TestRmDeletesADisabledSkillAndEveryCopy(t *testing.T) {
	f := newFixture(t)
	f.ok()
	writeSkill(t, filepath.Join(f.source, "skills"), "gone")
	f.ok()
	f.ok("skills", "disable", "gone")
	writeSkill(t, f.claude.Skills, "gone")
	f.ok("skills", "rm", "gone")
	truth(t, !exists(filepath.Join(f.source, "skills-disabled/gone")), "disabled copy kept")
	truth(t, !exists(filepath.Join(f.claude.Skills, "gone")), "own copy kept")
}

func TestRmRefusesAnUnknownSkillAndABadName(t *testing.T) {
	f := newFixture(t)
	f.ok()
	f.contains(f.fails("skills", "rm", "nothing"), "no such skill")
	f.contains(f.fails("skills", "rm", "../x"), "not a skill name")
}

func TestRmLeavesALinkSomeoneElseMade(t *testing.T) {
	f := newFixture(t)
	f.ok()
	elsewhere := writeSkill(t, filepath.Join(f.dir, "elsewhere"), "foreign")
	link := filepath.Join(f.claude.Skills, "foreign")
	mkdir(t, f.claude.Skills)
	truth(t, symlink(elsewhere, link), "symlink")
	f.contains(f.fails("skills", "rm", "foreign"), "no such skill")
	truth(t, isSymlink(link), "foreign link removed")
}

func TestRmDryRunWritesNothing(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "doomed")
	f.ok()
	f.contains(f.ok("skills", "rm", "doomed", "--dry-run"), "Would")
	truth(t, isDir(filepath.Join(f.source, "skills/doomed")), "skill deleted")
	truth(t, isSymlink(filepath.Join(f.claude.Skills, "doomed")), "link deleted")
}

func TestDisableHidesASkillFromEveryAgentAndEnableBringsItBack(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sleepy", "Zzz.")
	f.ok()
	f.ok("skills", "disable", "sleepy")
	truth(t, !exists(filepath.Join(f.source, "skills/sleepy")), "still shared")
	truth(t, isFile(filepath.Join(f.source, "skills-disabled/sleepy/SKILL.md")), "not kept")
	for _, provider := range []Provider{f.claude, f.opencode} {
		truth(t, !exists(filepath.Join(provider.Skills, "sleepy")), "agent still sees it")
	}
	f.ok("check")
	f.contains(f.ok("skills", "ls"), "sleepy")
	f.contains(f.ok("skills", "ls"), "disabled")
	f.contains(f.ok("setup"), "Already set up")
	truth(t, !exists(filepath.Join(f.source, "skills/sleepy")), "setup brought it back")

	f.ok("skills", "enable", "sleepy")
	truth(t, isFile(filepath.Join(f.source, "skills/sleepy/SKILL.md")), "not restored")
	truth(t, !exists(filepath.Join(f.source, "skills-disabled/sleepy")), "still disabled")
	for _, provider := range []Provider{f.claude, f.opencode} {
		equal(t, filepath.Join(f.home, ".agents/skills/sleepy"), readlink(t, filepath.Join(provider.Skills, "sleepy")))
	}
	f.ok("check")
}

func TestDisableAndEnableDoNothingWhenAlreadyDone(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sleepy")
	f.ok()
	f.contains(f.ok("skills", "enable", "sleepy"), "Nothing to do")
	f.ok("skills", "disable", "sleepy")
	f.contains(f.ok("skills", "disable", "sleepy"), "Nothing to do")
}

func TestDisableRefusesAnAgentOwnedAndAnUnknownSkill(t *testing.T) {
	f := newFixture(t)
	f.ok()
	writeSkill(t, f.claude.Skills, "claude-only")
	f.contains(f.fails("skills", "disable", "claude-only"), "skills rm")
	f.contains(f.fails("skills", "disable", "nothing"), "no such shared skill")
	f.contains(f.fails("skills", "enable", "nothing"), "no such disabled skill")
	f.contains(f.fails("skills", "enable", "../x"), "not a skill name")
}

func TestDisableDryRunWritesNothing(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sleepy")
	f.ok()
	f.ok("skills", "disable", "sleepy", "--dry-run")
	truth(t, isDir(filepath.Join(f.source, "skills/sleepy")), "skill moved")
	truth(t, isSymlink(filepath.Join(f.claude.Skills, "sleepy")), "link removed")
}

func TestEnableStopsOnAnAgentCopyThatDiffers(t *testing.T) {
	f := newFixture(t)
	writeSkill(t, filepath.Join(f.source, "skills"), "sleepy", "shared")
	f.ok()
	f.ok("skills", "disable", "sleepy")
	writeSkill(t, f.claude.Skills, "sleepy", "agent copy")
	f.contains(f.fails("skills", "enable", "sleepy"), "--force")
	truth(t, !exists(filepath.Join(f.source, "skills/sleepy")), "skill moved despite the conflict")
	f.ok("skills", "enable", "sleepy", "--force")
	truth(t, isSymlink(filepath.Join(f.claude.Skills, "sleepy")), "not linked")
}

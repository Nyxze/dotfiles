package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type fixture struct {
	t        *testing.T
	dir      string
	repo     string
	home     string
	source   string
	app      *App
	out      *bytes.Buffer
	claude   Provider
	codex    Provider
	opencode Provider
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	dir := resolve(t.TempDir())
	repo := filepath.Join(dir, "repo with spaces")
	home := filepath.Join(dir, "user home")
	mkdir(t, repo)
	mkdir(t, home)
	app, err := newApp(repo, filepath.Join(repo, "bin/managents"), home, func(string) string { return "" })
	if err != nil {
		t.Fatal(err)
	}
	return &fixture{
		t: t, dir: dir, repo: repo, home: home, source: filepath.Join(repo, ".agents"), app: app, out: &bytes.Buffer{},
		claude: app.Providers[0], codex: app.Providers[1], opencode: app.Providers[2],
	}
}

func mkdir(t *testing.T, path string) {
	t.Helper()
	if err := os.MkdirAll(path, 0o755); err != nil {
		t.Fatal(err)
	}
}

func write(t *testing.T, path, content string) {
	t.Helper()
	mkdir(t, filepath.Dir(path))
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func read(t *testing.T, path string) string {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

func writeSkill(t *testing.T, root, name string, body ...string) string {
	t.Helper()
	text := "Run the task."
	if len(body) > 0 {
		text = body[0]
	}
	directory := filepath.Join(root, name)
	write(t, filepath.Join(directory, "SKILL.md"), "---\nname: "+name+"\ndescription: Run "+name+".\n---\n\n"+text+"\n")
	return directory
}

func readlink(t *testing.T, path string) string {
	t.Helper()
	target, err := os.Readlink(path)
	if err != nil {
		t.Fatalf("%s: %v", path, err)
	}
	return target
}

// do runs managents and checks the exit code. A first argument that is a flag, or none, means setup.
func (f *fixture) do(expected int, args ...string) string {
	f.t.Helper()
	if len(args) == 0 || strings.HasPrefix(args[0], "--") {
		args = append([]string{"setup"}, args...)
	}
	f.out.Reset()
	code := run(args, f.out, f.out, func() (*App, error) { return f.app, nil })
	if code != expected {
		f.t.Fatalf("managents %s: exit %d, want %d\n%s", strings.Join(args, " "), code, expected, f.out.String())
	}
	return f.out.String()
}

func (f *fixture) ok(args ...string) string    { f.t.Helper(); return f.do(0, args...) }
func (f *fixture) fails(args ...string) string { f.t.Helper(); return f.do(1, args...) }

func (f *fixture) contains(output, want string) {
	f.t.Helper()
	if !strings.Contains(output, want) {
		f.t.Fatalf("output does not contain %q:\n%s", want, output)
	}
}

func (f *fixture) isLink(path string) bool { return isSymlink(path) }

func (f *fixture) backups(pattern string) []string {
	matches, err := filepath.Glob(filepath.Join(f.home, ".local/state/dotfiles/agent-backups", pattern))
	if err != nil {
		f.t.Fatal(err)
	}
	return matches
}

func (f *fixture) json(out string, into any) {
	f.t.Helper()
	if err := json.Unmarshal([]byte(out), into); err != nil {
		f.t.Fatalf("%v\n%s", err, out)
	}
}

func equal(t *testing.T, want, got any) {
	t.Helper()
	if want != got {
		t.Fatalf("want %v, got %v", want, got)
	}
}

func truth(t *testing.T, condition bool, message string) {
	t.Helper()
	if !condition {
		t.Fatal(message)
	}
}

func symlink(target, link string) bool { return os.Symlink(target, link) == nil }

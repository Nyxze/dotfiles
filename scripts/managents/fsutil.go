package main

import (
	"errors"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strings"
	"syscall"
)

func exists(path string) bool {
	_, err := os.Lstat(path)
	return err == nil
}

func isSymlink(path string) bool {
	info, err := os.Lstat(path)
	return err == nil && info.Mode()&os.ModeSymlink != 0
}

// isDir and isFile follow symlinks.
func isDir(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.IsDir()
}

func isFile(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.Mode().IsRegular()
}

func isUnder(path, directory string) bool {
	return strings.HasPrefix(path, directory+string(os.PathSeparator))
}

// resolve follows symlinks as far as the path exists, so a link to a missing target still resolves.
func resolve(path string) string {
	absolute, err := filepath.Abs(path)
	if err != nil {
		return filepath.Clean(path)
	}
	return resolveDepth(absolute, 0)
}

func resolveDepth(path string, depth int) string {
	rest := ""
	current := path
	for {
		if resolved, err := filepath.EvalSymlinks(current); err == nil {
			return filepath.Join(resolved, rest)
		}
		if depth < 40 && isSymlink(current) {
			pointer, err := os.Readlink(current)
			if err == nil {
				if !filepath.IsAbs(pointer) {
					pointer = filepath.Join(filepath.Dir(current), pointer)
				}
				return filepath.Join(resolveDepth(pointer, depth+1), rest)
			}
		}
		parent := filepath.Dir(current)
		if parent == current {
			return path
		}
		rest = filepath.Join(filepath.Base(current), rest)
		current = parent
	}
}

func resolvesTo(path, source string) bool {
	return isSymlink(path) && resolve(path) == resolve(source)
}

// snapshot is the comparable content of a file or of a directory tree.
func snapshot(path string) map[string]string {
	info, err := os.Lstat(path)
	if err != nil {
		return map[string]string{".": "none"}
	}
	if info.Mode()&os.ModeSymlink != 0 || !info.IsDir() {
		if isFile(path) {
			data, _ := os.ReadFile(path)
			return map[string]string{".": "file:" + string(data)}
		}
		return map[string]string{".": "none"}
	}
	tree := map[string]string{}
	filepath.WalkDir(path, func(item string, entry fs.DirEntry, err error) error {
		if err != nil || item == path {
			return nil
		}
		relative, _ := filepath.Rel(path, item)
		if entry.Type()&fs.ModeSymlink != 0 {
			pointer, _ := os.Readlink(item)
			tree[relative] = "link:" + pointer
		} else if entry.Type().IsRegular() {
			data, _ := os.ReadFile(item)
			tree[relative] = "file:" + string(data)
		}
		return nil
	})
	return tree
}

func sameContent(a, b string) bool {
	return exists(a) && exists(b) && !isSymlink(a) && reflect.DeepEqual(snapshot(a), snapshot(b))
}

// movePath renames, and copies then removes when the destination is on another filesystem.
func movePath(source, destination string) error {
	err := os.Rename(source, destination)
	if err == nil {
		return nil
	}
	if !errors.Is(err, syscall.EXDEV) {
		return err
	}
	if err := copyTree(source, destination); err != nil {
		return err
	}
	return os.RemoveAll(source)
}

// copyTree copies a file or a directory tree, keeping symlinks as links. The destination must not exist.
func copyTree(source, destination string) error {
	info, err := os.Lstat(source)
	if err != nil {
		return err
	}
	switch {
	case info.Mode()&os.ModeSymlink != 0:
		pointer, err := os.Readlink(source)
		if err != nil {
			return err
		}
		return os.Symlink(pointer, destination)
	case info.IsDir():
		if err := os.Mkdir(destination, info.Mode().Perm()); err != nil {
			return err
		}
		entries, err := os.ReadDir(source)
		if err != nil {
			return err
		}
		for _, entry := range entries {
			if err := copyTree(filepath.Join(source, entry.Name()), filepath.Join(destination, entry.Name())); err != nil {
				return err
			}
		}
		return nil
	}
	return copyFile(source, destination, info.Mode().Perm())
}

func copyFile(source, destination string, mode os.FileMode) error {
	in, err := os.Open(source)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(destination, os.O_WRONLY|os.O_CREATE|os.O_EXCL, mode)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for key := range m {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	return keys
}

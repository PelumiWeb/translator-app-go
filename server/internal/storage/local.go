// Package storage keeps audio: recordings, voices and speech, on this
// machine's disk (Local) or in Cloudflare R2 (R2).
package storage

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
)

// Local stores each blob as a file in one directory.
type Local struct {
	// os.Root (Go 1.24+) refuses any path that would leave its directory,
	// including "../" and symlinks, so a bad key cannot reach other files.
	root *os.Root
}

func NewLocal(dir string) (*Local, error) {
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, fmt.Errorf("creating audio directory: %w", err)
	}
	root, err := os.OpenRoot(dir)
	if err != nil {
		return nil, fmt.Errorf("opening audio directory: %w", err)
	}
	return &Local{root: root}, nil
}

// Put writes r to a new blob named key, replacing any existing one.
func (l *Local) Put(_ context.Context, key string, r io.Reader) error {
	f, err := l.root.Create(key)
	if err != nil {
		return fmt.Errorf("creating blob %s: %w", key, err)
	}

	_, copyErr := io.Copy(f, r)
	// Close can report a failed write that Copy did not see (the OS buffers
	// writes), so its error matters for files opened for writing.
	closeErr := f.Close()
	if err := errors.Join(copyErr, closeErr); err != nil {
		_ = l.root.Remove(key) // do not leave half a file behind
		return fmt.Errorf("writing blob %s: %w", key, err)
	}
	return nil
}

// Open returns the blob for reading. io.ReadSeekCloser, and not just a
// reader, because serving a file over HTTP with range support needs to seek.
func (l *Local) Open(_ context.Context, key string) (io.ReadSeekCloser, error) {
	f, err := l.root.Open(key)
	if err != nil {
		return nil, fmt.Errorf("opening blob %s: %w", key, err)
	}
	return f, nil
}

// Delete removes a blob. Deleting one that does not exist is not an error.
func (l *Local) Delete(_ context.Context, key string) error {
	err := l.root.Remove(key)
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("deleting blob %s: %w", key, err)
	}
	return nil
}

// Keys lists every blob.
func (l *Local) Keys() ([]string, error) {
	entries, err := fs.ReadDir(l.root.FS(), ".")
	if err != nil {
		return nil, fmt.Errorf("listing blobs: %w", err)
	}
	var keys []string
	for _, entry := range entries {
		if entry.Type().IsRegular() {
			keys = append(keys, entry.Name())
		}
	}
	return keys, nil
}

func (l *Local) Close() error {
	return l.root.Close()
}

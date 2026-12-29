package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"

	"github.com/PelumiWeb/translator-app-go/server/internal/api"
	"github.com/PelumiWeb/translator-app-go/server/internal/config"
	"github.com/PelumiWeb/translator-app-go/server/internal/storage"
)

// keptAudio is the audio that has to outlive the machine: voices, messages,
// the copies in reports and what listening links play, in R2 when it is set up and otherwise on this
// machine's disk. The audio of jobs is not among it: it is gone within the
// hour, and always on disk.
type keptAudio struct {
	folders []folder
	inR2    bool
}

type folder struct {
	name  string
	local *storage.Local
	r2    storage.R2
}

func openKeptAudio(cfg config.Config) (keptAudio, error) {
	set := 0
	for _, value := range []string{cfg.R2AccountID, cfg.R2Bucket, cfg.R2AccessKeyID, cfg.R2SecretAccessKey} {
		if value != "" {
			set++
		}
	}
	if set != 0 && set != 4 {
		return keptAudio{}, errors.New("R2 needs all of R2_ACCOUNT_ID, R2_BUCKET, R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY, or none of them")
	}

	kept := keptAudio{inR2: set == 4}
	for _, f := range []struct{ name, dir string }{
		{"voices", cfg.VoicesDir}, {"messages", cfg.MessagesDir}, {"reports", cfg.ReportsDir},
		{"links", cfg.LinksDir},
	} {
		local, err := storage.NewLocal(f.dir)
		if err != nil {
			kept.Close()
			return keptAudio{}, err
		}
		kept.folders = append(kept.folders, folder{name: f.name, local: local, r2: storage.R2{
			Endpoint:    "https://" + cfg.R2AccountID + ".r2.cloudflarestorage.com",
			Bucket:      cfg.R2Bucket,
			Prefix:      f.name + "/",
			Credentials: storage.Credentials{AccessKeyID: cfg.R2AccessKeyID, SecretAccessKey: cfg.R2SecretAccessKey},
		}})
	}
	return kept, nil
}

func (k keptAudio) voices() api.AudioStore   { return k.store(0) }
func (k keptAudio) messages() api.AudioStore { return k.store(1) }
func (k keptAudio) reports() api.AudioStore  { return k.store(2) }
func (k keptAudio) links() api.AudioStore    { return k.store(3) }

func (k keptAudio) store(i int) api.AudioStore {
	if k.inR2 {
		return k.folders[i].r2
	}
	return k.folders[i].local
}

func (k keptAudio) where() string {
	if k.inR2 {
		return "Cloudflare R2"
	}
	return "this machine's disk"
}

func (k keptAudio) Close() {
	for _, f := range k.folders {
		f.local.Close()
	}
}

// copyToR2 copies what is on the disk to R2. What is there already, at the
// same size, is left alone, so a run that was cut short can be run again.
//
// Run it with the server stopped: something a person deletes between the
// copy and the switch would be deleted from the disk only. The originals
// stay, for the owner to delete once the copies are known to play, and soon:
// from the switch on, deleting something no longer reaches them.
func (k keptAudio) copyToR2(ctx context.Context, out io.Writer) error {
	if !k.inR2 {
		return errors.New("R2 is not set up: set R2_ACCOUNT_ID and the three beside it first")
	}
	for _, f := range k.folders {
		keys, err := f.local.Keys()
		if err != nil {
			return err
		}
		copied, there := 0, 0
		for _, key := range keys {
			done, err := f.copy(ctx, key)
			if err != nil {
				return fmt.Errorf("copying %s/%s, after %d copied: %w", f.name, key, copied, err)
			}
			if done {
				copied++
			} else {
				there++
			}
		}
		fmt.Fprintf(out, "%-9s %d copied, %d already there\n", f.name, copied, there)
	}
	return nil
}

func (f folder) copy(ctx context.Context, key string) (copied bool, err error) {
	file, err := f.local.Open(ctx, key)
	if err != nil {
		if errors.Is(err, fs.ErrNotExist) {
			return false, nil // deleted since it was listed
		}
		return false, err
	}
	defer file.Close()
	size, err := file.Seek(0, io.SeekEnd)
	if err != nil {
		return false, err
	}
	if _, err := file.Seek(0, io.SeekStart); err != nil {
		return false, err
	}
	switch there, err := f.r2.Size(ctx, key); {
	case err == nil && there == size:
		return false, nil
	case err != nil && !errors.Is(err, fs.ErrNotExist):
		return false, err
	}
	return true, f.r2.Put(ctx, key, file)
}

package api

import (
	"net/http"
	"time"
)

// AudioLinker is an AudioStore whose audio phones can download from it
// directly, by a link that works for a short time (storage.R2).
type AudioLinker interface {
	Link(key string, ttl time.Duration) (string, error)
}

// How long a phone has to start a download. It follows the link at once.
const audioLinkTTL = 5 * time.Minute

// serveAudio answers with the audio kept under key, or with a redirect to
// where it can be downloaded. It returns an error, having answered nothing,
// when the audio cannot be had.
//
// Following a redirect to another host, both phones leave out the session's
// token, which R2 must not be sent: the link carries its own signature.
func serveAudio(w http.ResponseWriter, r *http.Request, store AudioStore, key, name string) error {
	// It is one person's voice: keep it, and the link to it, out of any
	// shared cache between here and the phone.
	const private = "private, no-store"

	if linker, ok := store.(AudioLinker); ok {
		link, err := linker.Link(key, audioLinkTTL)
		if err != nil {
			return err
		}
		w.Header().Set("Cache-Control", private)
		http.Redirect(w, r, link, http.StatusFound)
		return nil
	}

	file, err := store.Open(r.Context(), key)
	if err != nil {
		return err
	}
	defer file.Close()
	w.Header().Set("Content-Type", "audio/wav")
	w.Header().Set("Cache-Control", private)
	// As for model files, ServeContent gives range requests for free. The
	// zero time means "no Last-Modified header".
	http.ServeContent(w, r, name, time.Time{}, file)
	return nil
}

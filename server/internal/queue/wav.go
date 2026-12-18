package queue

import (
	"encoding/binary"
	"unicode/utf8"
)

// speechMS is how long a piece of speech lasts, in milliseconds: read from
// its WAV header, or when that cannot be read, estimated from its words as
// speech not yet made is (msPerCharacter). When the engine is asked for
// compressed audio (checkpoint 18.13), this has to read that instead.
func speechMS(wav []byte, text string) int {
	if ms, ok := wavMS(wav); ok {
		return ms
	}
	return utf8.RuneCountInString(text) * msPerCharacter
}

// wavMS reads a WAV file's length from its chunks: the size of its "data"
// chunk over the bytes per second its "fmt " chunk gives. Every number in the
// format is little-endian, and a chunk of odd size is padded with one byte.
func wavMS(wav []byte) (ms int, ok bool) {
	if len(wav) < 12 || string(wav[0:4]) != "RIFF" || string(wav[8:12]) != "WAVE" {
		return 0, false
	}
	var bytesPerSecond uint64
	for rest := wav[12:]; len(rest) >= 8; {
		id, size, body := string(rest[0:4]), uint64(binary.LittleEndian.Uint32(rest[4:8])), rest[8:]
		switch id {
		case "fmt ":
			if len(body) < 16 {
				return 0, false
			}
			bytesPerSecond = uint64(binary.LittleEndian.Uint32(body[8:12]))
		case "data":
			if bytesPerSecond == 0 {
				return 0, false
			}
			// A header written before the end of a stream may claim more
			// than there is; what is there is what plays.
			return int(min(size, uint64(len(body))) * 1000 / bytesPerSecond), true
		}
		next := size + size%2
		if next > uint64(len(body)) {
			return 0, false
		}
		rest = body[next:]
	}
	return 0, false
}

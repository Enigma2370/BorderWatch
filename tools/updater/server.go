package main

// The window's back end: a tiny web server on 127.0.0.1 only, reachable
// only with a random token in the address, that the window (ui/index.html)
// talks to. It does exactly what the buttons say and nothing else.

import (
	"crypto/rand"
	"embed"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io/fs"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

//go:embed ui
var uiFiles embed.FS

type app struct {
	mu        sync.Mutex
	folder    string
	latest    *release
	latestErr string
	checked   time.Time
	lastSeen  time.Time
	token     string
	host      string
	quit      chan struct{}
	quitOnce  sync.Once
}

type stateJSON struct {
	Folder    string `json:"folder"`
	Installed string `json:"installed"`
	Backup    string `json:"backup"`
	Latest    string `json:"latest"`
	Notes     string `json:"notes"`
	Published string `json:"published"`
	LatestErr string `json:"latestErr"`
	Checking  bool   `json:"checking"`
	GameOpen  bool   `json:"gameOpen"`
	Message   string `json:"message,omitempty"`
	Error     string `json:"error,omitempty"`
}

func newApp() *app {
	b := make([]byte, 16)
	rand.Read(b)
	return &app{token: hex.EncodeToString(b), folder: autoFolder(), quit: make(chan struct{}), lastSeen: time.Now()}
}

func (a *app) state() stateJSON {
	a.mu.Lock()
	defer a.mu.Unlock()
	s := stateJSON{Folder: a.folder, LatestErr: a.latestErr}
	if a.folder != "" {
		s.Installed = installedVersion(filepath.Join(a.folder, addonName))
		if s.Installed == "" && hasAddon(a.folder) {
			s.Installed = "?"
		}
		s.Backup = backupVersion(a.folder)
		s.GameOpen = gameRunning(a.folder)
	}
	if a.latest != nil {
		s.Latest = strings.TrimPrefix(a.latest.Tag, "v")
		s.Notes = a.latest.Notes
		s.Published = a.latest.Published
	}
	return s
}

func (a *app) check() {
	rel, err := latestRelease()
	a.mu.Lock()
	defer a.mu.Unlock()
	a.checked = time.Now()
	if err != nil {
		a.latestErr = err.Error()
		return
	}
	a.latest, a.latestErr = rel, ""
}

var errGameOpen = errors.New("World of Warcraft is running. Close the game first: it keeps Border Watch's files open, so Windows won't let them be replaced")

func (a *app) doInstall() (string, error) {
	a.mu.Lock()
	folder, rel := a.folder, a.latest
	a.mu.Unlock()
	if folder == "" {
		return "", errors.New("choose your AddOns folder first")
	}
	if gameRunning(folder) {
		return "", errGameOpen
	}
	if rel == nil {
		a.check()
		a.mu.Lock()
		rel = a.latest
		a.mu.Unlock()
		if rel == nil {
			return "", errors.New("couldn't reach GitHub, try again in a bit")
		}
	}
	data, err := download(rel.AssetURL)
	if err != nil {
		return "", err
	}
	v := strings.TrimPrefix(rel.Tag, "v")
	if err := install(folder, data, v); err != nil {
		return "", err
	}
	return "Border Watch v" + v + " is installed. If the game is running, restart it to load the update.", nil
}

// ---------------------------------------------------------------- HTTP

func (a *app) guard(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		// Only this window: right host (blocks DNS rebinding), right token.
		if r.Host != a.host {
			http.Error(w, "no", http.StatusForbidden)
			return
		}
		a.mu.Lock()
		a.lastSeen = time.Now()
		a.mu.Unlock()
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Referrer-Policy", "no-referrer")
		if r.Method == http.MethodPost {
			// a page elsewhere can't set this header without our permission (CORS)
			if r.Header.Get("X-Token") != a.token {
				http.Error(w, "no", http.StatusForbidden)
				return
			}
		}
		h(w, r)
	}
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(v)
}

func readJSON(r *http.Request, v any) error {
	defer r.Body.Close()
	return json.NewDecoder(http.MaxBytesReader(nil, r.Body, 1<<16)).Decode(v)
}

func (a *app) reply(w http.ResponseWriter, msg string, err error) {
	s := a.state()
	s.Message = msg
	if err != nil {
		s.Error = err.Error()
	}
	writeJSON(w, s)
}

func post(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "POST only", http.StatusMethodNotAllowed)
			return
		}
		h(w, r)
	}
}

func (a *app) routes() http.Handler {
	mux := http.NewServeMux()
	base := "/" + a.token
	ui, _ := fs.Sub(uiFiles, "ui")

	mux.HandleFunc(base+"/", a.guard(func(w http.ResponseWriter, r *http.Request) {
		name := strings.TrimPrefix(r.URL.Path, base+"/")
		if name == "" {
			name = "index.html"
		}
		if name == "background" {
			a.serveBackground(w, r, ui)
			return
		}
		if name == "index.html" {
			b, _ := fs.ReadFile(ui, "index.html")
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Header().Set("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; connect-src 'self'")
			w.Write([]byte(strings.ReplaceAll(string(b), "{{TOKEN}}", a.token)))
			return
		}
		http.ServeFileFS(w, r, ui, name)
	}))
	mux.HandleFunc(base+"/api/state", a.guard(func(w http.ResponseWriter, r *http.Request) { writeJSON(w, a.state()) }))
	mux.HandleFunc(base+"/api/check", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		a.check()
		a.reply(w, "", nil)
	})))
	mux.HandleFunc(base+"/api/install", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		msg, err := a.doInstall()
		a.reply(w, msg, err)
	})))
	mux.HandleFunc(base+"/api/folder", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		var in struct{ Path string }
		if err := readJSON(r, &in); err != nil {
			a.reply(w, "", err)
			return
		}
		p := normalize(in.Path)
		if p == "" {
			a.reply(w, "", errors.New("that isn't an Interface\\AddOns folder"))
			return
		}
		a.mu.Lock()
		a.folder = p
		a.mu.Unlock()
		var msg string
		if err := saveFolder(p); err != nil {
			msg = "Using this folder (couldn't remember it for next time: " + err.Error() + ")"
		}
		a.reply(w, msg, nil)
	})))
	mux.HandleFunc(base+"/api/browse", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		var in struct{ Path string }
		readJSON(r, &in)
		l := browse(in.Path)
		if in.Path == "" {
			// detected folders first, for one-click picking
			for _, c := range candidates() {
				l.Dirs = append([]dirEntry{{Name: c, Path: c, IsAddOns: true, HasBW: hasAddon(c)}}, l.Dirs...)
			}
		}
		writeJSON(w, l)
	})))
	mux.HandleFunc(base+"/api/backup/delete", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		err := deleteBackup(a.state().Folder)
		a.reply(w, ok(err, "Backup deleted."), err)
	})))
	mux.HandleFunc(base+"/api/backup/restore", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		f := a.state().Folder
		err := errGameOpen
		if !gameRunning(f) {
			err = restoreBackup(f)
		}
		a.reply(w, ok(err, "Backup restored. If the game is running, restart it to load it."), err)
	})))
	mux.HandleFunc(base+"/api/uninstall", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		f := a.state().Folder
		err := errGameOpen
		if !gameRunning(f) {
			err = uninstall(f)
		}
		a.reply(w, ok(err, "Border Watch is uninstalled. It's kept as the backup until you delete it."), err)
	})))
	mux.HandleFunc(base+"/api/open", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		var in struct{ What string }
		readJSON(r, &in)
		s := a.state()
		switch in.What {
		case "folder":
			if s.Folder != "" {
				openPath(s.Folder)
			}
		case "releases":
			openPath("https://github.com/" + repo + "/releases")
		}
		a.reply(w, "", nil)
	})))
	mux.HandleFunc(base+"/api/quit", a.guard(post(func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]bool{"ok": true})
		go func() { time.Sleep(200 * time.Millisecond); a.stop() }()
	})))
	return mux
}

func ok(err error, msg string) string {
	if err != nil {
		return ""
	}
	return msg
}

// A background.png / background.jpg next to the program wins (so the art can
// be swapped without rebuilding), then one built in, else none (the page
// draws its own).
func (a *app) serveBackground(w http.ResponseWriter, r *http.Request, ui fs.FS) {
	for _, n := range []string{"background.png", "background.jpg", "background.jpeg", "background.webp"} {
		p := filepath.Join(exeDir(), n)
		if st, err := os.Stat(p); err == nil && !st.IsDir() && st.Size() < 30<<20 {
			http.ServeFile(w, r, p)
			return
		}
	}
	for _, n := range []string{"background.png", "background.jpg", "background.jpeg", "background.webp"} {
		if _, err := fs.Stat(ui, n); err == nil {
			http.ServeFileFS(w, r, ui, n)
			return
		}
	}
	http.NotFound(w, r)
}

func (a *app) stop() { a.quitOnce.Do(func() { close(a.quit) }) }

// Start serving on a free 127.0.0.1 port; returns the window's address.
func (a *app) start() (string, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return "", err
	}
	a.host = ln.Addr().String()
	srv := &http.Server{Handler: a.routes(), ReadHeaderTimeout: 10 * time.Second}
	go srv.Serve(ln)
	go a.check()
	// If the window goes away without saying so, don't linger forever.
	go func() {
		for {
			select {
			case <-a.quit:
				return
			case <-time.After(30 * time.Second):
				a.mu.Lock()
				idle := time.Since(a.lastSeen)
				a.mu.Unlock()
				if idle > 10*time.Minute {
					a.stop()
					return
				}
			}
		}
	}()
	return "http://" + a.host + "/" + a.token + "/", nil
}

package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestServerGuards(t *testing.T) {
	a := &app{token: "tok", host: "127.0.0.1:1234", quit: make(chan struct{})}
	h := a.routes()
	do := func(method, path, host, token string) int {
		r := httptest.NewRequest(method, path, strings.NewReader("{}"))
		r.Host = host
		if token != "" {
			r.Header.Set("X-Token", token)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w.Code
	}
	if c := do("GET", "/tok/api/state", "127.0.0.1:1234", ""); c != 200 {
		t.Errorf("state: %d", c)
	}
	if c := do("GET", "/tok/api/state", "evil.example:1234", ""); c != http.StatusForbidden {
		t.Errorf("other host allowed: %d", c)
	}
	if c := do("GET", "/wrong/api/state", "127.0.0.1:1234", ""); c == 200 {
		t.Errorf("wrong token allowed: %d", c)
	}
	if c := do("POST", "/tok/api/uninstall", "127.0.0.1:1234", ""); c != http.StatusForbidden {
		t.Errorf("POST without token header allowed: %d", c)
	}
	if c := do("GET", "/tok/api/uninstall", "127.0.0.1:1234", "tok"); c != http.StatusMethodNotAllowed {
		t.Errorf("GET uninstall allowed: %d", c)
	}
	if c := do("GET", "/tok/", "127.0.0.1:1234", ""); c != 200 {
		t.Errorf("page: %d", c)
	}
}

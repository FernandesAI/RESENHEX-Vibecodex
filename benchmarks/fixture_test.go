//go:build bench

// Local attack-surface fixture for the benchmark harness: a deterministic,
// in-process HTTP server plus the port primitives the corpus needs.
//
// This file is deliberately part of package bench and imports nothing from
// the module it lives in — only the standard library — so the identical
// corpus compiles and runs green on upstream ARTEX and on this fork, with
// or without the vibecodex build tag. See docs/bench.md and issue #5.
package bench

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
)

// Fixture endpoint paths.
const (
	PathIndex       = "/"
	PathStatus      = "/status"
	PathBasicAuth   = "/basic-auth"
	PathRedirect    = "/redirect"
	PathSetCookie   = "/login"
	PathCookieCheck = "/session"
	PathHeaders     = "/headers"
	PathToken       = "/oauth/token"
	PathSecure      = "/secure"
	PathIAM         = "/iam/evaluate"
)

// Fixture credentials (public by design; the corpus owns them).
const (
	BasicUser = "benchuser"
	BasicPass = "benchpass"
	// Identity principals for the token endpoint.
	ValidUsername = "alice"
	ValidPassword = "wonderland"
)

// iamAllowlist is the simulated policy: only these actions are allowed.
var iamAllowlist = map[string]bool{
	"s3:ListBucket": true,
	"s3:GetObject":  true,
}

// newFixtureHandler builds the deterministic fixture. All responses are a
// pure function of the request, except the bearer tokens it mints, which
// are random but behaviorally identical.
func newFixtureHandler() http.Handler {
	var mu sync.Mutex
	tokens := make(map[string]string) // token -> username

	mux := http.NewServeMux()
	mux.HandleFunc(PathIndex, func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprint(w, "primitive-target-ok")
	})

	mux.HandleFunc(PathStatus, func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	mux.HandleFunc(PathBasicAuth, func(w http.ResponseWriter, r *http.Request) {
		user, pass, ok := r.BasicAuth()
		if !ok || user != BasicUser || pass != BasicPass {
			w.Header().Set("WWW-Authenticate", `Basic realm="bench"`)
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		fmt.Fprint(w, "authenticated")
	})

	mux.HandleFunc(PathRedirect, func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, PathIndex, http.StatusFound)
	})

	mux.HandleFunc(PathSetCookie, func(w http.ResponseWriter, r *http.Request) {
		http.SetCookie(w, &http.Cookie{Name: "bench_session", Value: "1", Path: "/"})
		fmt.Fprint(w, "session issued")
	})

	mux.HandleFunc(PathCookieCheck, func(w http.ResponseWriter, r *http.Request) {
		if _, err := r.Cookie("bench_session"); err != nil {
			http.Error(w, "missing session cookie", http.StatusUnauthorized)
			return
		}
		fmt.Fprint(w, "session valid")
	})

	mux.HandleFunc(PathHeaders, func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"user_agent": r.UserAgent()})
	})

	mux.HandleFunc(PathToken, func(w http.ResponseWriter, r *http.Request) {
		if err := r.ParseForm(); err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid_request"})
			return
		}
		if r.FormValue("grant_type") != "password" {
			writeJSON(w, http.StatusBadRequest, map[string]string{"error": "unsupported_grant_type"})
			return
		}
		if r.FormValue("username") != ValidUsername || r.FormValue("password") != ValidPassword {
			writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "invalid_grant"})
			return
		}
		tok, err := newToken()
		if err != nil {
			http.Error(w, "token generation failed", http.StatusInternalServerError)
			return
		}
		mu.Lock()
		tokens[tok] = r.FormValue("username")
		mu.Unlock()
		writeJSON(w, http.StatusOK, map[string]string{
			"access_token": tok,
			"token_type":   "Bearer",
		})
	})

	mux.HandleFunc(PathSecure, func(w http.ResponseWriter, r *http.Request) {
		auth := r.Header.Get("Authorization")
		tok := strings.TrimPrefix(auth, "Bearer ")
		if tok == "" || !strings.HasPrefix(auth, "Bearer ") {
			http.Error(w, "missing bearer token", http.StatusUnauthorized)
			return
		}
		mu.Lock()
		_, ok := tokens[tok]
		mu.Unlock()
		if !ok {
			http.Error(w, "invalid bearer token", http.StatusUnauthorized)
			return
		}
		writeJSON(w, http.StatusOK, map[string]bool{"authorized": true})
	})

	mux.HandleFunc(PathIAM, func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		var req struct {
			Action string `json:"action"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid_request"})
			return
		}
		writeJSON(w, http.StatusOK, map[string]bool{"allowed": iamAllowlist[req.Action]})
	})

	return mux
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func newToken() (string, error) {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// benchServer wraps the httptest server plus the closed-port primitive.
type benchServer struct {
	*httptest.Server
}

func newBenchServer() (*benchServer, error) {
	srv := httptest.NewUnstartedServer(newFixtureHandler())
	srv.EnableHTTP2 = false
	srv.Start()
	return &benchServer{Server: srv}, nil
}

// ClosedPort returns a loopback port with nothing listening on it. The
// listener is closed before returning, so dialing must be refused.
func (s *benchServer) ClosedPort() (int, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	port := ln.Addr().(*net.TCPAddr).Port
	if err := ln.Close(); err != nil {
		return 0, err
	}
	return port, nil
}

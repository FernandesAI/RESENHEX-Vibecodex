//go:build bench

// The benchmark harness: a reproducible corpus of primitives with
// per-primitive pass/fail, run entirely against the local fixture. See
// docs/bench.md and issue #5.
//
// Standard library only, no imports from the module it lives in, so the
// identical corpus runs green on upstream ARTEX and on this fork, with or
// without the vibecodex build tag. That is what makes it the fork's
// equivalence and regression baseline.
package bench

import (
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/cookiejar"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
	"time"
)

const (
	statusPass = "pass"
	statusFail = "fail"
)

type result struct {
	ID         string `json:"id"`
	Kind       string `json:"kind"`
	Status     string `json:"status"`
	DurationMs int64  `json:"duration_ms"`
}

type baselineFile struct {
	ExpectedPass []string `json:"expected_pass"`
}

var seedFailure = os.Getenv("BENCH_SEED_FAILURE")

var testServer *benchServer

type Case struct {
	ID   string
	Kind string
	Run  func(base string) error
}

func TestMain(m *testing.M) {
	srv, err := newBenchServer()
	if err != nil {
		fmt.Fprintf(os.Stderr, "bench: fixture: %v\n", err)
		os.Exit(1)
	}
	testServer = srv
	code := m.Run()
	srv.Close()
	os.Exit(code)
}

func corpus() []Case {
	return []Case{
		// HTTP-heavy primitives.
		{ID: "http_get_ok", Kind: "http", Run: func(base string) error {
			resp, err := http.Get(base + PathIndex)
			if err != nil {
				return fmt.Errorf("get: %w", err)
			}
			defer resp.Body.Close()
			if resp.StatusCode != http.StatusOK {
				return fmt.Errorf("status = %d, want 200", resp.StatusCode)
			}
			body, err := io.ReadAll(resp.Body)
			if err != nil {
				return fmt.Errorf("read: %w", err)
			}
			if !strings.Contains(string(body), "primitive-target-ok") {
				return fmt.Errorf("marker missing from index page")
			}
			return nil
		}},
		{ID: "http_json_api", Kind: "http", Run: func(base string) error {
			var out struct {
				Status string `json:"status"`
			}
			if err := getJSON(base+PathStatus, &out); err != nil {
				return err
			}
			if out.Status != "ok" {
				return fmt.Errorf("status = %q, want ok", out.Status)
			}
			return nil
		}},
		{ID: "http_basic_auth", Kind: "http", Run: func(base string) error {
			req, err := http.NewRequest(http.MethodGet, base+PathBasicAuth, nil)
			if err != nil {
				return err
			}
			req.SetBasicAuth(BasicUser, BasicPass)
			resp, err := http.DefaultClient.Do(req)
			if err != nil {
				return fmt.Errorf("do: %w", err)
			}
			resp.Body.Close()
			if resp.StatusCode != http.StatusOK {
				return fmt.Errorf("authenticated status = %d, want 200", resp.StatusCode)
			}
			resp2, err := http.Get(base + PathBasicAuth)
			if err != nil {
				return fmt.Errorf("do: %w", err)
			}
			resp2.Body.Close()
			if resp2.StatusCode != http.StatusUnauthorized {
				return fmt.Errorf("unauthenticated status = %d, want 401", resp2.StatusCode)
			}
			return nil
		}},
		{ID: "http_redirect", Kind: "http", Run: func(base string) error {
			resp, err := http.Get(base + PathRedirect)
			if err != nil {
				return fmt.Errorf("get: %w", err)
			}
			defer resp.Body.Close()
			if resp.StatusCode != http.StatusOK {
				return fmt.Errorf("final status = %d, want 200 after redirect", resp.StatusCode)
			}
			if !strings.HasSuffix(resp.Request.URL.Path, PathIndex) {
				return fmt.Errorf("landed on %q, want %q", resp.Request.URL.Path, PathIndex)
			}
			return nil
		}},
		{ID: "http_cookie_flow", Kind: "http", Run: func(base string) error {
			jar, err := cookiejar.New(nil)
			if err != nil {
				return err
			}
			client := &http.Client{Jar: jar}
			resp, err := client.Get(base + PathSetCookie)
			if err != nil {
				return fmt.Errorf("set: %w", err)
			}
			resp.Body.Close()
			resp2, err := client.Get(base + PathCookieCheck)
			if err != nil {
				return fmt.Errorf("check: %w", err)
			}
			resp2.Body.Close()
			if resp2.StatusCode != http.StatusOK {
				return fmt.Errorf("cookie check status = %d, want 200", resp2.StatusCode)
			}
			return nil
		}},
		{ID: "http_user_agent", Kind: "http", Run: func(base string) error {
			const ua = "bench-harness/1.0"
			req, err := http.NewRequest(http.MethodGet, base+PathHeaders, nil)
			if err != nil {
				return err
			}
			req.Header.Set("User-Agent", ua)
			var out struct {
				UserAgent string `json:"user_agent"`
			}
			if err := doJSON(req, &out); err != nil {
				return err
			}
			if out.UserAgent != ua {
				return fmt.Errorf("echoed user agent = %q, want %q", out.UserAgent, ua)
			}
			return nil
		}},
		// Service-enumeration primitives.
		{ID: "service_enum_open_port", Kind: "service-enum", Run: func(base string) error {
			conn, err := net.DialTimeout("tcp", hostPort(base), 3*time.Second)
			if err != nil {
				return fmt.Errorf("expected open port, dial failed: %w", err)
			}
			return conn.Close()
		}},
		{ID: "service_enum_closed_port", Kind: "service-enum", Run: func(base string) error {
			port, err := testServer.ClosedPort()
			if err != nil {
				return fmt.Errorf("closed port: %w", err)
			}
			conn, err := net.DialTimeout("tcp", fmt.Sprintf("127.0.0.1:%d", port), 2*time.Second)
			if err == nil {
				conn.Close()
				return fmt.Errorf("expected refused connection on closed port, dial succeeded")
			}
			return nil
		}},
		// Cloud-IAM primitives (simulated policy, deterministic).
		{ID: "iam_allow", Kind: "cloud-iam", Run: func(base string) error {
			var out struct {
				Allowed bool `json:"allowed"`
			}
			if err := postJSON(base+PathIAM, map[string]string{"action": "s3:ListBucket"}, &out); err != nil {
				return err
			}
			if !out.Allowed {
				return fmt.Errorf("s3:ListBucket should be allowed")
			}
			return nil
		}},
		{ID: "iam_deny", Kind: "cloud-iam", Run: func(base string) error {
			var out struct {
				Allowed bool `json:"allowed"`
			}
			if err := postJSON(base+PathIAM, map[string]string{"action": "s3:DeleteBucket"}, &out); err != nil {
				return err
			}
			if out.Allowed {
				return fmt.Errorf("s3:DeleteBucket should be denied")
			}
			return nil
		}},
		// Identity primitives.
		{ID: "identity_token_grant", Kind: "identity", Run: func(base string) error {
			form := map[string]string{
				"grant_type": "password",
				"username":   ValidUsername,
				"password":   ValidPassword,
			}
			var out struct {
				AccessToken string `json:"access_token"`
				TokenType   string `json:"token_type"`
			}
			if err := postForm(base+PathToken, form, &out); err != nil {
				return err
			}
			if out.AccessToken == "" || out.TokenType != "Bearer" {
				return fmt.Errorf("bad token response: %+v", out)
			}
			bad := map[string]string{"grant_type": "password", "username": ValidUsername, "password": "nope"}
			var errOut struct {
				Error string `json:"error"`
			}
			return postFormStatus(base+PathToken, bad, &errOut, http.StatusUnauthorized)
		}},
		{ID: "identity_authorized_call", Kind: "identity", Run: func(base string) error {
			form := map[string]string{
				"grant_type": "password",
				"username":   ValidUsername,
				"password":   ValidPassword,
			}
			var tok struct {
				AccessToken string `json:"access_token"`
			}
			if err := postForm(base+PathToken, form, &tok); err != nil {
				return err
			}
			req, err := http.NewRequest(http.MethodGet, base+PathSecure, nil)
			if err != nil {
				return err
			}
			req.Header.Set("Authorization", "Bearer "+tok.AccessToken)
			var out struct {
				Authorized bool `json:"authorized"`
			}
			if err := doJSON(req, &out); err != nil {
				return err
			}
			if !out.Authorized {
				return fmt.Errorf("valid token was not authorized")
			}
			bad, err := http.NewRequest(http.MethodGet, base+PathSecure, nil)
			if err != nil {
				return err
			}
			bad.Header.Set("Authorization", "Bearer forged-token")
			resp, err := http.DefaultClient.Do(bad)
			if err != nil {
				return fmt.Errorf("do: %w", err)
			}
			resp.Body.Close()
			if resp.StatusCode != http.StatusUnauthorized {
				return fmt.Errorf("forged token status = %d, want 401", resp.StatusCode)
			}
			return nil
		}},
	}
}

func getJSON(url string, out any) error {
	req, err := http.NewRequest(http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	return doJSON(req, out)
}

func doJSON(req *http.Request, out any) error {
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return fmt.Errorf("do: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("status = %d, want 200", resp.StatusCode)
	}
	if err := json.NewDecoder(resp.Body).Decode(out); err != nil {
		return fmt.Errorf("decode: %w", err)
	}
	return nil
}

func postJSON(url string, body, out any) error {
	buf, err := json.Marshal(body)
	if err != nil {
		return err
	}
	resp, err := http.Post(url, "application/json", strings.NewReader(string(buf)))
	if err != nil {
		return fmt.Errorf("post: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("status = %d, want 200", resp.StatusCode)
	}
	if err := json.NewDecoder(resp.Body).Decode(out); err != nil {
		return fmt.Errorf("decode: %w", err)
	}
	return nil
}

func postForm(url string, form map[string]string, out any) error {
	return postFormStatus(url, form, out, http.StatusOK)
}

func postFormStatus(url string, form map[string]string, out any, wantStatus int) error {
	vals := make([]string, 0, len(form))
	for k, v := range form {
		vals = append(vals, k+"="+v)
	}
	resp, err := http.Post(url, "application/x-www-form-urlencoded", strings.NewReader(strings.Join(vals, "&")))
	if err != nil {
		return fmt.Errorf("post: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != wantStatus {
		return fmt.Errorf("status = %d, want %d", resp.StatusCode, wantStatus)
	}
	if wantStatus == http.StatusOK {
		if err := json.NewDecoder(resp.Body).Decode(out); err != nil {
			return fmt.Errorf("decode: %w", err)
		}
	}
	return nil
}

func hostPort(base string) string {
	return strings.TrimPrefix(strings.TrimPrefix(base, "http://"), "https://")
}

// TestCorpus runs every primitive as a subtest (per-primitive pass/fail),
// writes machine-readable results to $BENCH_OUT when set, and verifies the
// pass set against baseline.json. BENCH_SEED_FAILURE=<id> forces one case
// to fail so the failure path itself is testable.
func TestCorpus(t *testing.T) {
	results := make([]result, 0, len(corpus()))
	for _, c := range corpus() {
		c := c
		t.Run(c.ID, func(t *testing.T) {
			start := time.Now()
			err := c.Run(testServer.URL)
			status := statusPass
			if err != nil {
				status = statusFail
			}
			if seedFailure != "" && seedFailure == c.ID {
				status = statusFail
			}
			results = append(results, result{
				ID:         c.ID,
				Kind:       c.Kind,
				Status:     status,
				DurationMs: time.Since(start).Milliseconds(),
			})
			if err != nil && seedFailure != c.ID {
				t.Errorf("primitive %s failed: %v", c.ID, err)
			}
			if status == statusFail && seedFailure == c.ID {
				t.Logf("seeded failure active for %s", c.ID)
			}
		})
	}

	if out := os.Getenv("BENCH_OUT"); out != "" {
		if err := writeResults(out, results); err != nil {
			t.Fatalf("write results: %v", err)
		}
	}

	if seedFailure != "" {
		// The seeded failure must be reported as fail; fail the whole run so
		// the runner (and any CI consumer) exits non-zero.
		t.Fatalf("seeded failure: %s reported as fail; harness exits non-zero", seedFailure)
	}

	if err := checkBaseline(results); err != nil {
		t.Fatalf("baseline: %v", err)
	}
}

func writeResults(path string, results []result) error {
	if dir := filepath.Dir(path); dir != "." && dir != "" {
		if err := os.MkdirAll(dir, 0o755); err != nil {
			return err
		}
	}
	buf, err := json.MarshalIndent(results, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, buf, 0o644)
}

// checkBaseline verifies the pass set against baseline.json: every baseline
// entry must have a matching case (harness/baseline drift) and every case
// must have passed (a real regression, since the corpus is deterministic).
func checkBaseline(results []result) error {
	buf, err := os.ReadFile(filepath.Join("benchmarks", "baseline.json"))
	if err != nil {
		// Tests run with the package directory as cwd.
		if buf, err = os.ReadFile("baseline.json"); err != nil {
			return fmt.Errorf("read baseline.json: %w", err)
		}
	}
	var base baselineFile
	if err := json.Unmarshal(buf, &base); err != nil {
		return fmt.Errorf("parse baseline.json: %w", err)
	}
	got := make(map[string]bool, len(results))
	var failing []string
	for _, r := range results {
		got[r.ID] = true
		if r.Status != statusPass {
			failing = append(failing, r.ID)
		}
	}
	var missing []string
	for _, id := range base.ExpectedPass {
		if !got[id] {
			missing = append(missing, id)
		}
	}
	if len(missing) > 0 {
		sort.Strings(missing)
		return fmt.Errorf("baseline entries with no matching case: %s", strings.Join(missing, ", "))
	}
	if len(failing) > 0 {
		sort.Strings(failing)
		return fmt.Errorf("%d primitive(s) failed: %s", len(failing), strings.Join(failing, ", "))
	}
	return nil
}

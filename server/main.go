// Kruschtelkiste is a small inventory for a hobby room: what is in which box, and how much is left.
package main

import (
	"context"
	"crypto/rand"
	"embed"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path"
	"strings"
	"syscall"
	"time"

	"kruschtelkiste/api"
	"kruschtelkiste/products"
	"kruschtelkiste/store"
)

//go:embed all:web
var webFiles embed.FS

func main() {
	log.SetFlags(log.LstdFlags)
	if err := run(os.Args[1:]); err != nil {
		log.Fatal(err)
	}
}

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func run(args []string) error {
	addr := env("KRUSCHTEL_ADDR", ":8080")
	if len(args) == 1 && args[0] == "health" {
		return health(addr)
	}
	s, err := store.Open(env("KRUSCHTEL_DATA", "data"))
	if err != nil {
		return err
	}
	defer s.Close()

	switch {
	case len(args) == 0:
		return serve(s, addr)
	case len(args) == 2 && args[0] == "backup":
		return s.Backup(args[1])
	case len(args) == 2 && args[0] == "password":
		// The new password comes from stdin, so it does not end up in the shell history.
		fmt.Fprint(os.Stderr, "Neues Passwort: ")
		data, err := io.ReadAll(io.LimitReader(os.Stdin, 2000))
		if err != nil {
			return err
		}
		line, _, _ := strings.Cut(string(data), "\n")
		return s.SetPassword(args[1], strings.TrimRight(line, "\r"))
	}
	return errors.New("Aufruf: kruschtelkiste [backup DATEI | password NAME | health]")
}

func health(addr string) error {
	c := http.Client{Timeout: 3 * time.Second}
	res, err := c.Get("http://127.0.0.1" + addr[strings.LastIndex(addr, ":"):] + "/api/status")
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return errors.New(res.Status)
	}
	return nil
}

func serve(s *store.Store, addr string) error {
	users, err := s.Users()
	if err != nil {
		return err
	}
	code := ""
	if len(users) == 0 {
		code = rand.Text()[:10]
		log.Printf("Noch kein Benutzer vorhanden. Einrichtungscode: %s", code)
	}
	mux := http.NewServeMux()
	lookup := products.New().Lookup
	if env("KRUSCHTEL_LOOKUP", "on") == "off" {
		lookup = nil
	}
	mux.Handle("/api/", api.New(s, code, lookup))
	mux.Handle("/", web())

	srv := &http.Server{
		Addr: addr, Handler: headers(mux),
		ReadHeaderTimeout: 10 * time.Second, ReadTimeout: 2 * time.Minute, IdleTimeout: 2 * time.Minute,
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	failed := make(chan error, 1)
	go func() { failed <- srv.ListenAndServe() }()
	log.Printf("Kruschtelkiste läuft auf %s", addr)
	select {
	case err := <-failed:
		return err
	case <-ctx.Done():
		ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
		defer cancel()
		return srv.Shutdown(ctx)
	}
}

func headers(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Referrer-Policy", "same-origin")
		h.Set("Content-Security-Policy", "default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
		next.ServeHTTP(w, r)
	})
}

// web serves the built interface; unknown paths get index.html, because the page does its own routing.
func web() http.Handler {
	root, err := fs.Sub(webFiles, "web")
	if err != nil {
		panic(err)
	}
	files := http.FileServerFS(root)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		name := strings.TrimPrefix(path.Clean(r.URL.Path), "/")
		if info, err := fs.Stat(root, name); err == nil && !info.IsDir() && name != "index.html" {
			if strings.HasPrefix(name, "assets/") {
				w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
			}
			files.ServeHTTP(w, r)
			return
		}
		if strings.HasPrefix(name, "assets/") {
			http.NotFound(w, r)
			return
		}
		page, err := fs.ReadFile(root, "index.html")
		if err != nil {
			http.Error(w, "Die Weboberfläche ist nicht eingebaut. Bitte zuerst im Ordner web 'npm run build' ausführen.", http.StatusNotFound)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-cache")
		w.Write(page)
	})
}

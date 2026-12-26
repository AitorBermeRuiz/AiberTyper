//go:build windows

package main

import (
	"bytes"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestRequest(t *testing.T) {
	var got string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		got = r.Method + " " + r.URL.RequestURI() + " " + r.Header.Get("Content-Type") + " " + string(body)
		switch r.URL.Path {
		case "/long":
			w.Write(bytes.Repeat([]byte("x"), maxAnswer+1))
		case "/chunks":
			w.Write(bytes.Repeat([]byte("x"), 10_000))
		case "/scores":
			io.WriteString(w, `{"ok":true}`)
		default:
			w.WriteHeader(404)
		}
	}))
	defer server.Close()
	answer, err := request("POST", server.URL+"/scores", []byte(`{"name":"Íñigo"}`))
	if err != nil || string(answer) != `{"ok":true}` || got != `POST /scores application/json {"name":"Íñigo"}` {
		t.Errorf("POST: %q, %v; the server got %q", answer, err, got)
	}
	if _, err := request("GET", server.URL+"/scores?lang=es&collection=general", nil); err != nil || got != "GET /scores?lang=es&collection=general  " {
		t.Errorf("GET: %v; the server got %q", err, got)
	}
	if answer, err := request("GET", server.URL+"/chunks", nil); err != nil || len(answer) != 10_000 {
		t.Errorf("a longer answer: %d bytes, %v", len(answer), err)
	}
	for _, path := range []string{"/nothing", "/long"} {
		if _, err := request("GET", server.URL+path, nil); err == nil {
			t.Errorf("%s gives no error", path)
		}
	}
	url := server.URL
	server.Close()
	if _, err := request("GET", url+"/scores", nil); err == nil {
		t.Error("a closed server gives no error")
	}
}

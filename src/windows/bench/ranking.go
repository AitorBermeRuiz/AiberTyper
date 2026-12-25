//go:build windows

package main

import (
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// rankingServer answers like the Worker in server/, on this computer: the bench never reaches the real ranking.
type rankingServer struct {
	url    string
	mu     sync.Mutex
	gets   int
	scores []map[string]any // bodies of POST /scores
}

func startRankingServer() *rankingServer {
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		fail("ranking server: %v", err)
	}
	s := &rankingServer{url: "http://" + l.Addr().String()}
	go http.Serve(l, s)
	return s
}

func (s *rankingServer) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	s.mu.Lock()
	defer s.mu.Unlock()
	w.Header().Set("Content-Type", "application/json")
	if r.Method == "POST" {
		var score map[string]any
		if json.NewDecoder(r.Body).Decode(&score) != nil {
			w.WriteHeader(400)
			return
		}
		s.scores = append(s.scores, score)
		fmt.Fprint(w, `{"ok":true}`)
		return
	}
	s.gets++
	names := []string{"Marta", "Íñigo", "RandomUser-3F9A1C2B", "Lucía", "teclas", "RandomUser-0B77D1E4", "Noa", "Pau", "Ane", "Bruno"}
	top := []map[string]any{}
	for i := range 20 {
		top = append(top, map[string]any{"rank": i + 1, "name": names[i%len(names)], "wpm": 121.6 - 3.4*float64(i), "accuracy": 0.98,
			"date": "2026-12-13T10:00:00.000Z", "mine": false})
	}
	var me any
	if len(s.scores) > 0 && s.scores[0]["device"] == r.URL.Query().Get("device") {
		me = map[string]any{"rank": 27, "name": s.scores[0]["name"], "wpm": 48.2, "accuracy": 1, "date": "2026-12-13T10:00:00.000Z", "mine": true}
	}
	json.NewEncoder(w).Encode(map[string]any{"top": top, "me": me})
}

// seen is how many GETs and POSTs arrived.
func (s *rankingServer) seen() (gets, posts int) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.gets, len(s.scores)
}

// sent describes the first score, for the checks: name, collection and accuracy.
func (s *rankingServer) sent() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	if len(s.scores) == 0 {
		return "nothing"
	}
	score := s.scores[0]
	return strings.TrimSpace(fmt.Sprint(score["name"], "/", score["collection"], "/", score["accuracy"]))
}

// rankingSteps checks the opt-in: no request until a name is typed, then the board is read and a round is sent, and an
// emptied name stops both. It returns the private memory (MB) with the ranking on screen.
func rankingSteps(a *app, s *rankingServer, shots string, check func(bool, string), measure func(string, float64, func())) float64 {
	wait := func(gets, posts int) bool { // for requests on their way
		for range 50 {
			if g, p := s.seen(); g >= gets && p >= posts {
				return true
			}
			time.Sleep(100 * time.Millisecond)
		}
		return false
	}
	a.send("settings ranking")
	time.Sleep(500 * time.Millisecond) // its first frame sets what can be clicked
	a.send("settings-shot " + filepath.Join(shots, "settings-ranking-off.png"))
	gets, posts := s.seen()
	check(gets == 0 && posts == 0, fmt.Sprintf("without a name the app makes no request: %d GET, %d POST", gets, posts))

	check(a.clickOn("ranking-name"), "the ranking name field is clickable")
	typeText("Íñigo PC")
	check(wait(1, 0), "typing a name reads the ranking")
	time.Sleep(300 * time.Millisecond)
	if gets, _ = s.seen(); gets != 1 {
		check(false, fmt.Sprintf("typing a name reads the ranking once, not %d times", gets))
	}
	a.send("settings-close")

	a.send("show")
	collection := field(a.send("state"), "collection")
	a.send("type 400")
	check(wait(1, 1), "a round that counts is sent")
	check(s.sent() == "Íñigo PC/"+collection+"/1", "the score sent: "+s.sent())
	a.send("hide")

	time.Sleep(300 * time.Millisecond) // the app reads the server's answer
	a.send("settings ranking")
	time.Sleep(500 * time.Millisecond)
	check(wait(2, 1), "opening the tab after a round reads the ranking again")
	time.Sleep(300 * time.Millisecond)
	a.send("settings-shot " + filepath.Join(shots, "settings-ranking.png"))
	a.send("settings-shot " + filepath.Join(shots, "settings-ranking@2x.png") + " 2 600")
	measure("Ranking on screen", idleCPUBudget, func() { time.Sleep(5 * time.Second) })
	memory := a.stat("private_kb") / 1024

	check(a.clickOn("ranking-name"), "the ranking name field is clickable again")
	press(0x11, 'A') // Ctrl+A, Delete
	press(0x2E)
	a.send("settings-close")
	before, _ := s.seen()
	a.send("show")
	a.send("type 400")
	a.send("hide")
	time.Sleep(500 * time.Millisecond)
	gets, posts = s.seen()
	check(gets == before && posts == 1, fmt.Sprintf("an emptied name stops the requests: %d GET, %d POST more", gets-before, posts-1))
	return memory
}

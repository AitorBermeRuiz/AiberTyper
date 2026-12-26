//go:build windows

package main

import (
	"bufio"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
	"unsafe"

	"aibertyper/typer"
)

// --bench: windows/bench drives this instance through stdin, with a temporary history and settings, never the
// user's (runBench in main.swift). `--bench first-launch` keeps the welcome and opens the panel by itself, as a fresh
// install does; plain --bench has no welcome. Commands, one per line, each answered with one line:
//
//	show, hide              like the shortcut and Esc
//	type <wpm> [chars]      types the round's next characters (all by default) as WM_CHAR messages
//	key <name>              performs a panel key: tab, shift+tab, esc, enter, back, down, ctrl+f
//	char <text>             types text as WM_CHAR messages
//	shot <file.png>         saves the last frame, transparent shadow included
//	state                   visible, picking, result, foreground, window position…
//	stats                   CPU time and memory of this process
//	scale <n>               draws at n× from now on, whatever the monitor (screenshots of high-DPI rendering)
//	where <id>              screen pixel at the middle of a clickable area (ids in view.go: new, close, es, en, rowN…)
//	settings <tab>          opens the settings window on a tab, by its title in lower case
//	settings-state          visible, foreground, tab, scroll, focus of the settings window
//	settings-shot <file.png> [scale] [height]  saves the tab, whole when the height (DIPs) is left out
//	settings-close          closes it
//	import, hotkey          run the import or Cambiar atajo… flow; they answer once its dialogs close
//
// End of input deletes the temporary folder and quits.
type bench struct {
	dir   string
	app   *app
	mu    sync.Mutex
	queue []func()
	out   *bufio.Writer
	// cyclesPerMS turns the process's CPU cycles into time. GetProcessTimes charges a whole 15.6 ms clock tick to whoever
	// runs when it ends, and the panel's timers fire on those ticks: the same frames read as 0.5 % or as 20 %.
	cyclesPerMS float64
}

var (
	pQueryProcessCycleTime = kernel32.NewProc("QueryProcessCycleTime")
	pQueryThreadCycleTime  = kernel32.NewProc("QueryThreadCycleTime")
)

// cycleRate is the CPU cycles this thread counts in a millisecond of work: the best of five 10 ms spins, since a spin
// that was interrupted counts fewer.
func cycleRate() float64 {
	thread, _, _ := kernel32.NewProc("GetCurrentThread").Call()
	best := 0.0
	for range 5 {
		var from, to uint64
		start := time.Now()
		pQueryThreadCycleTime.Call(thread, uintptr(unsafe.Pointer(&from)))
		for time.Since(start) < 10*time.Millisecond {
		}
		pQueryThreadCycleTime.Call(thread, uintptr(unsafe.Pointer(&to)))
		best = max(best, float64(to-from)/(float64(time.Since(start).Microseconds())/1000))
	}
	return best
}

func newBench() *bench {
	dir, err := os.MkdirTemp("", "aiber-bench-")
	if err != nil {
		panic(err)
	}
	// Key stats with one weak key, so the results show a tip and the quotes are weighed, as for a user with some rounds.
	stats := typer.NewKeyStats()
	for r := 'a'; r <= 'z'; r++ {
		stats.Keys[string(r)] = typer.Tally{Hits: 400, Misses: 4}
	}
	stats.Keys["p"] = typer.Tally{Hits: 164, Misses: 36}
	stats.Slips["p"] = map[string]float64{"o": 36}
	// Less weak ones and a slow one, for the tip deck and both measures of Análisis.
	stats.Keys["y"], stats.Slips["y"] = typer.Tally{Hits: 170, Misses: 30}, map[string]float64{"t": 30}
	stats.Keys["b"], stats.Slips["b"] = typer.Tally{Hits: 182, Misses: 18}, map[string]float64{"v": 18}
	for i, r := range "qwertyuiopasdfghjklzxcvbnm" {
		mean := 0.15 + 0.01*float64(i*7%11-5)
		if r == 'z' {
			mean = 0.26
		}
		stats.KeyTimes[string(r)] = typer.Timing{Count: 200, Sum: 200 * mean, Squares: 200 * (mean*mean + 0.0004)}
	}
	if err := stats.Save(filepath.Join(dir, "stats.json")); err != nil {
		panic(err)
	}
	return &bench{dir: dir, out: bufio.NewWriter(os.Stdout), cyclesPerMS: cycleRate()}
}

func (b *bench) reply(format string, args ...any) {
	fmt.Fprintf(b.out, format+"\n", args...)
	b.out.Flush()
}

// post runs f on the main thread.
func (b *bench) post(f func()) {
	b.mu.Lock()
	b.queue = append(b.queue, f)
	b.mu.Unlock()
	pPostMessageW.Call(b.app.owner, wmAppRun, 0, 0)
}

func (b *bench) run() {
	b.mu.Lock()
	queue := b.queue
	b.queue = nil
	b.mu.Unlock()
	for _, f := range queue {
		f()
	}
}

func (b *bench) start(a *app) {
	b.app = a
	b.reply("ready %s", b.dir)
	go func() {
		in := bufio.NewScanner(os.Stdin)
		for in.Scan() {
			fields := strings.Fields(in.Text())
			if len(fields) == 0 {
				continue
			}
			done := make(chan struct{})
			b.post(func() { b.command(fields, done) })
			<-done
		}
		b.post(func() {
			// The benchmark's rounds and settings never outlive the run.
			os.RemoveAll(b.dir)
			pPostQuitMessage.Call(0)
		})
	}()
}

func (b *bench) command(f []string, done chan struct{}) {
	a, p := b.app, b.app.panel
	reply := func(format string, args ...any) {
		b.reply(format, args...)
		close(done)
	}
	switch f[0] {
	case "show":
		a.show()
		reply("shown")
	case "hide":
		a.hide(true)
		reply("hidden")
	case "type":
		wpm, _ := strconv.ParseFloat(arg(f, 1, "80"), 64)
		target := a.session.Round.Target
		from := len(a.session.Round.Typed())
		n, _ := strconv.Atoi(arg(f, 2, strconv.Itoa(len(target)-from)))
		chars := target[from:min(len(target), from+n)]
		gap := time.Duration(float64(time.Minute) / (wpm * 5))
		go func() {
			// Real messages through the panel's queue: the same path as a key press after TranslateMessage.
			for _, r := range chars {
				pPostMessageW.Call(p.hwnd, wmChar, uintptr(r), 0)
				time.Sleep(gap)
			}
			time.Sleep(300 * time.Millisecond)
			b.post(func() {
				s := a.session
				wpm, acc := 0, 0
				if s.Result != nil {
					wpm, acc = int(s.Result.WPM), int(s.Result.Accuracy*100)
				}
				reply("typed chars=%d wpm=%d accuracy=%d finished=%v", len(chars), wpm, acc, s.Result != nil)
			})
		}()
	case "char":
		for _, r := range strings.Join(f[1:], " ") {
			pPostMessageW.Call(p.hwnd, wmChar, uintptr(r), 0)
		}
		b.post(func() { reply("typed") })
	case "key":
		vk, ctrl, shift := map[string]int{"tab": typer.VKTab, "shift+tab": typer.VKTab, "esc": typer.VKEscape, "enter": typer.VKReturn,
			"back": typer.VKBack, "down": typer.VKDown, "ctrl+f": 'F'}[arg(f, 1, "")], strings.HasPrefix(arg(f, 1, ""), "ctrl+"), strings.HasPrefix(arg(f, 1, ""), "shift+")
		a.session.Visible = p.visible()
		act := typer.PanelKey(vk, ctrl, shift, false, a.session.Picking)
		if act.Kind == typer.Pass && vk == typer.VKBack {
			p.char(0x08)
		} else {
			p.perform(act)
		}
		p.render()
		reply("key")
	case "shot":
		p.settle()
		p.render()
		path, _ := filepath.Abs(arg(f, 1, "shot.png"))
		if err := savePNG(p.frame.bmp, path); err != nil {
			reply("error %v", err)
			return
		}
		reply("shot %s", path)
	case "scale":
		n, _ := strconv.ParseFloat(arg(f, 1, "0"), 32)
		p.scaleOverride = float32(n)
		p.render()
		reply("scale %v", n)
	case "state":
		fg, _, _ := pGetForegroundWindow.Call()
		reply("visible=%v welcome=%v picking=%v result=%v foreground=%v hotkey=%v chars=%d lang=%s collection=%s pos=%d,%d scale=%v", p.visible(),
			a.session.Welcome, a.session.Picking, a.session.Result != nil, fg == p.hwnd, a.hotKeyOK, len(a.session.Round.Target), a.session.Lang,
			a.session.Collection.ID, p.x, p.y, p.scale)
	case "settings":
		a.showSettings()
		w := a.settingsWin
		for i, page := range a.settingsPages() {
			if strings.EqualFold(page.title, arg(f, 1, "")) {
				w.setPage(i)
			}
		}
		reply("settings %s", a.settingsPages()[w.page].title)
	case "settings-state":
		w := a.settingsWin
		reply("visible=%v foreground=%v tab=%s scroll=%.0f focus=%s tip=%d day=%d", w.hwnd != 0, w.active(), a.settingsPages()[w.page].title,
			w.scroll, w.focus, w.analysis.tip, w.history.pinned)
	case "settings-shot":
		scale, _ := strconv.ParseFloat(arg(f, 2, "1"), 32)
		height, _ := strconv.ParseFloat(arg(f, 3, "0"), 32)
		path, _ := filepath.Abs(arg(f, 1, "settings.png"))
		if err := a.settingsWin.snapshot(path, float32(scale), float32(height)); err != nil {
			reply("error %v", err)
			return
		}
		reply("shot %s", path)
	case "settings-close":
		a.settingsWin.close()
		reply("closed")
	case "where":
		if w := a.settingsWin; w.hwnd != 0 {
			pt := point{}
			pClientToScreen.Call(w.hwnd, uintptr(unsafe.Pointer(&pt)))
			for _, h := range w.hits {
				if h.id == arg(f, 1, "") {
					reply("at %d %d", pt.X+int32((h.x+h.w/2)*w.scale), pt.Y+int32((h.y+h.h/2)*w.scale))
					return
				}
			}
		}
		for _, h := range p.hits {
			if h.id == arg(f, 1, "") {
				reply("at %d %d", p.x+int32((h.x+h.w/2)*p.scale), p.y+int32((h.y+h.h/2)*p.scale))
				return
			}
		}
		reply("none")
	case "import":
		a.importCollections()
		reply("imported collection=%s visible=%v", a.session.Collection.ID, p.visible())
	case "hotkey":
		a.changeHotKey()
		reply("hotkey %s ok=%v", a.hotKey.Label(), a.hotKeyOK)
	case "mem": // lab
		reply("%s", labMem())
	case "map": // lab
		reply("%s", labMap())
	case "presents": // lab: what a partial present costs by size
		out := ""
		one := func(name string, r rect) {
			from := a.labCycles(b)
			t := time.Now()
			for range 200 {
				p.presentPart(r)
			}
			out += fmt.Sprintf(" %s=%.3f/%.3f", name, float64(time.Since(t).Microseconds())/200000, (a.labCycles(b)-from)/200)
		}
		W, H := int32(p.w), int32(p.h)
		one("tiny", rect{100, 100, 104, 120})
		one("line", rect{40, 200, W - 40, 230})
		one("half", rect{40, 100, W - 40, H / 2})
		one("all", rect{0, 0, W, H})
		reply("presents wall/cpu ms%s", out)
	case "free": // lab
		debug.FreeOSMemory()
		reply("%s", labMem())
	case "stats":
		self, _ := syscallCurrentProcess()
		var cycles uint64
		pQueryProcessCycleTime.Call(self, uintptr(unsafe.Pointer(&cycles)))
		mem := memoryCounters{}
		mem.CB = uint32(unsafe.Sizeof(mem))
		pGetProcessMemoryInfo.Call(self, uintptr(unsafe.Pointer(&mem)), uintptr(mem.CB))
		avg := 0.0
		if p.renderN > 0 {
			avg = float64(p.renderSum.Microseconds()) / float64(p.renderN) / 1000
		}
		slide := 0.0
		if p.slideN > 0 {
			slide = float64(p.slideSum.Microseconds()) / float64(p.slideN) / 1000
		}
		reply("stats cpu_ms=%.1f ws_kb=%d peak_ws_kb=%d private_kb=%d render_n=%d render_avg_ms=%.2f render_max_ms=%.2f slide_n=%d slide_avg_ms=%.3f", float64(cycles)/b.cyclesPerMS,
			mem.WorkingSetSize/1024, mem.PeakWorkingSetSize/1024, mem.PrivateUsage/1024, p.renderN, avg, float64(p.renderMax.Microseconds())/1000, p.slideN, slide)
		p.renderN, p.renderSum, p.renderMax, p.slideN, p.slideSum = 0, 0, 0, 0, 0
	default:
		reply("unknown")
	}
}

func arg(f []string, i int, fallback string) string {
	if i < len(f) {
		return f[i]
	}
	return fallback
}

func syscallCurrentProcess() (uintptr, error) {
	h, _, _ := kernel32.NewProc("GetCurrentProcess").Call()
	return h, nil
}

// lab: temporary breakdowns.
var labT [6]time.Duration

func labMark(i int, from *time.Time) {
	t := time.Now()
	labT[i] += t.Sub(*from)
	*from = t
}

func labMem() string {
	self, _ := syscallCurrentProcess()
	mem := memoryCounters{}
	mem.CB = uint32(unsafe.Sizeof(mem))
	pGetProcessMemoryInfo.Call(self, uintptr(unsafe.Pointer(&mem)), uintptr(mem.CB))
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	k := func(n uint64) uint64 { return n / 1024 }
	out := fmt.Sprintf("private=%d ws=%d | go heapsys=%d inuse=%d alloc=%d released=%d stack=%d mspan=%d gcsys=%d other=%d buck=%d numgc=%d | measured=%d | ms restore+whole=%.1f draw=%.1f flush=%.1f ghost=%.1f present=%.1f timer=%.1f",
		mem.PrivateUsage/1024, mem.WorkingSetSize/1024, k(m.HeapSys), k(m.HeapInuse), k(m.HeapAlloc), k(m.HeapReleased), k(m.StackSys), k(m.MSpanSys+m.MCacheSys), k(m.GCSys), k(m.OtherSys), k(m.BuckHashSys), m.NumGC, len(measured),
		labT[0].Seconds()*1000, labT[1].Seconds()*1000, labT[2].Seconds()*1000, labT[3].Seconds()*1000, labT[4].Seconds()*1000, labT[5].Seconds()*1000)
	labT = [6]time.Duration{}
	return out
}

func (a *app) labCycles(b *bench) float64 {
	self, _ := syscallCurrentProcess()
	var n uint64
	pQueryProcessCycleTime.Call(self, uintptr(unsafe.Pointer(&n)))
	return float64(n) / b.cyclesPerMS
}

// labMap lists the largest private allocations: committed and resident KB.
func labMap() string {
	type mbi struct {
		Base, AllocBase       uintptr
		AllocProtect, part, _ uint32
		Size                  uintptr
		State, Protect, Type  uint32
		_                     uint32
	}
	vq := kernel32.NewProc("VirtualQuery")
	ws := kernel32.NewProc("K32QueryWorkingSetEx")
	self, _ := syscallCurrentProcess()
	type sum struct {
		base             uintptr
		commit, resident uintptr
		kind             uint32
		prot             uint32
	}
	sums := map[uintptr]*sum{}
	var totals [3]struct{ commit, resident, private uintptr }
	var addr uintptr
	for {
		var m mbi
		if r, _, _ := vq.Call(addr, uintptr(unsafe.Pointer(&m)), unsafe.Sizeof(m)); r == 0 {
			break
		}
		if m.State == 0x1000 {
			k := 0
			switch m.Type {
			case 0x20000:
				k = 0
			case 0x40000:
				k = 1
			default:
				k = 2
			}
			s := sums[m.AllocBase]
			if s == nil {
				s = &sum{base: m.AllocBase, kind: uint32(k), prot: m.Protect}
				sums[m.AllocBase] = s
			}
			s.commit += m.Size
			totals[k].commit += m.Size
			const batch = 512
			type ex struct{ va, attr uintptr }
			for off := uintptr(0); off < m.Size; off += batch * 4096 {
				n := min(batch, int((m.Size-off)/4096))
				var pages [batch]ex
				for i := range n {
					pages[i].va = m.Base + off + uintptr(i)*4096
				}
				ws.Call(self, uintptr(unsafe.Pointer(&pages[0])), uintptr(n)*16)
				for i := range n {
					if pages[i].attr&1 != 0 {
						s.resident += 4096
						totals[k].resident += 4096
						if pages[i].attr&(1<<15) == 0 {
							totals[k].private += 4096
						}
					}
				}
			}
		}
		addr = m.Base + m.Size
	}
	var all []*sum
	for _, s := range sums {
		if s.kind == 0 {
			all = append(all, s)
		}
	}
	slices.SortFunc(all, func(a, b *sum) int { return int(b.commit) - int(a.commit) })
	out := ""
	for k, n := range []string{"private", "mapped", "image"} {
		out += fmt.Sprintf("%s commit=%d resident=%d notshared=%d; ", n, totals[k].commit/1024, totals[k].resident/1024, totals[k].private/1024)
	}
	for _, s := range all[:min(28, len(all))] {
		out += fmt.Sprintf(" %x:%d/%d", s.base, s.commit/1024, s.resident/1024)
	}
	return out
}

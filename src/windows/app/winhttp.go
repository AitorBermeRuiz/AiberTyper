//go:build windows

package main

import (
	"fmt"
	"net/url"
	"strconv"
	"syscall"
	"unsafe"
)

// The app's only network code, for the online ranking: WinHTTP, part of Windows, with the system's proxy and
// certificates. winhttp.dll loads with the first request, so it costs nothing while the user is not in the ranking
// (net/http would add its own TLS stack to the program for everyone).

var (
	winhttp                    = syscall.NewLazyDLL("winhttp.dll")
	pWinHttpOpen               = winhttp.NewProc("WinHttpOpen")
	pWinHttpSetTimeouts        = winhttp.NewProc("WinHttpSetTimeouts")
	pWinHttpConnect            = winhttp.NewProc("WinHttpConnect")
	pWinHttpOpenRequest        = winhttp.NewProc("WinHttpOpenRequest")
	pWinHttpSendRequest        = winhttp.NewProc("WinHttpSendRequest")
	pWinHttpReceive            = winhttp.NewProc("WinHttpReceiveResponse")
	pWinHttpQueryHeaders       = winhttp.NewProc("WinHttpQueryHeaders")
	pWinHttpReadData           = winhttp.NewProc("WinHttpReadData")
	pWinHttpCloseHandle        = winhttp.NewProc("WinHttpCloseHandle")
	errAnswerTooLong     error = fmt.Errorf("answer over %d bytes", maxAnswer)
)

const (
	winhttpAutomaticProxy = 4
	winhttpSecure         = 0x00800000
	winhttpStatusNumber   = 19 | 0x20000000 // WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER
	// maxAnswer is far over a ranking of 21 rows.
	maxAnswer = 64 * 1024
)

// request sends one HTTP request and returns the body of a 200 answer. It blocks: never call it on the main thread.
func request(method, address string, body []byte) ([]byte, error) {
	u, err := url.Parse(address)
	if err != nil {
		return nil, err
	}
	port, flags := 443, uintptr(winhttpSecure)
	if u.Scheme == "http" { // the bench's local server
		port, flags = 80, 0
	}
	if p := u.Port(); p != "" {
		if port, err = strconv.Atoi(p); err != nil {
			return nil, err
		}
	}
	if err := winhttp.Load(); err != nil {
		return nil, err
	}
	session, _, err := pWinHttpOpen.Call(uintptr(unsafe.Pointer(wstr("AiberTyper"))), winhttpAutomaticProxy, 0, 0, 0)
	if session == 0 {
		return nil, err
	}
	defer pWinHttpCloseHandle.Call(session)
	pWinHttpSetTimeouts.Call(session, 10_000, 10_000, 10_000, 10_000) // resolve, connect, send, receive: ms
	connection, _, err := pWinHttpConnect.Call(session, uintptr(unsafe.Pointer(wstr(u.Hostname()))), uintptr(port), 0)
	if connection == 0 {
		return nil, err
	}
	defer pWinHttpCloseHandle.Call(connection)
	r, _, err := pWinHttpOpenRequest.Call(connection, uintptr(unsafe.Pointer(wstr(method))), uintptr(unsafe.Pointer(wstr(u.RequestURI()))),
		0, 0, 0, flags)
	if r == 0 {
		return nil, err
	}
	defer pWinHttpCloseHandle.Call(r)
	var headers *uint16
	var headersLen uintptr
	var data *byte
	if len(body) > 0 {
		headers, headersLen, data = wstr("Content-Type: application/json"), uintptr(^uint32(0)), &body[0] // -1: NUL-terminated
	}
	if ok, _, err := pWinHttpSendRequest.Call(r, uintptr(unsafe.Pointer(headers)), headersLen, uintptr(unsafe.Pointer(data)),
		uintptr(len(body)), uintptr(len(body)), 0); ok == 0 {
		return nil, err
	}
	if ok, _, err := pWinHttpReceive.Call(r, 0); ok == 0 {
		return nil, err
	}
	var status uint32
	size := uint32(unsafe.Sizeof(status))
	if ok, _, err := pWinHttpQueryHeaders.Call(r, winhttpStatusNumber, 0, uintptr(unsafe.Pointer(&status)),
		uintptr(unsafe.Pointer(&size)), 0); ok == 0 {
		return nil, err
	}
	if status != 200 {
		return nil, fmt.Errorf("status %d", status)
	}
	var answer []byte
	chunk := make([]byte, 4096)
	for {
		var n uint32
		if ok, _, err := pWinHttpReadData.Call(r, uintptr(unsafe.Pointer(&chunk[0])), uintptr(len(chunk)), uintptr(unsafe.Pointer(&n))); ok == 0 {
			return nil, err
		}
		if n == 0 {
			return answer, nil
		}
		if answer = append(answer, chunk[:n]...); len(answer) > maxAnswer {
			return nil, errAnswerTooLong
		}
	}
}

package api

import (
	"net"
	"net/http"
	"net/netip"
	"strings"
)

// client tells visitors apart by address, so one of them cannot use up the attempts of the others.
// Behind a tunnel or proxy the address is in a header. That is only believed if the connection comes
// from a private network, because anybody else could write whatever they like into it.
func client(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}
	addr, err := netip.ParseAddr(host)
	if err != nil {
		return host
	}
	addr = addr.Unmap()
	if addr.IsPrivate() || addr.IsLoopback() || addr.IsLinkLocalUnicast() {
		if a, err := netip.ParseAddr(forwarded(r)); err == nil {
			addr = a.Unmap()
		}
	}
	addr = addr.WithZone("")
	if addr.Is6() {
		// One IPv6 connection usually comes with a whole /64 network.
		p, _ := addr.Prefix(64)
		return p.String()
	}
	return addr.String()
}

// forwarded is the visitor as named by Cloudflare, otherwise the entry the nearest proxy added.
func forwarded(r *http.Request) string {
	if ip := r.Header.Get("CF-Connecting-IP"); ip != "" {
		return strings.TrimSpace(ip)
	}
	all := strings.Join(r.Header.Values("X-Forwarded-For"), ",")
	return strings.TrimSpace(all[strings.LastIndex(all, ",")+1:])
}

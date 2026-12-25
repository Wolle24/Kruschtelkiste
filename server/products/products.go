// Package products looks up barcodes in Open Food Facts, a free database kept by volunteers.
package products

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"
)

const (
	// The database allows 15 lookups per minute and address.
	perMinute = 14
	timeout   = 6 * time.Second
	maxPhoto  = 5 << 20
	userAgent = "home-inventory/1.0"
)

var (
	ErrNotFound = errors.New("Produkt nicht gefunden")
	errTooMany  = errors.New("zu viele Abfragen in einer Minute")
)

type Product struct {
	Name  string
	Tags  []string
	Photo []byte
}

type Client struct {
	url  string
	http *http.Client
	mu   sync.Mutex
	past []time.Time
}

func New() *Client {
	return &Client{url: "https://world.openfoodfacts.org", http: &http.Client{Timeout: timeout}}
}

func (c *Client) Lookup(ctx context.Context, barcode string) (Product, error) {
	if !c.allow(time.Now()) {
		return Product{}, errTooMany
	}
	// Name and photo together; whoever scans is waiting.
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	data, err := c.get(ctx, c.url+"/api/v3.6/product/"+url.PathEscape(barcode)+
		"?lc=de&fields=product_name,product_name_de,brands,quantity,categories_tags,image_front_url", 1<<20)
	if err != nil {
		return Product{}, err
	}
	var answer struct {
		Product struct {
			Name       string   `json:"product_name"`
			German     string   `json:"product_name_de"`
			Brands     string   `json:"brands"`
			Quantity   string   `json:"quantity"`
			Categories []string `json:"categories_tags"`
			Photo      string   `json:"image_front_url"`
		} `json:"product"`
	}
	if err := json.Unmarshal(data, &answer); err != nil {
		return Product{}, fmt.Errorf("unlesbare Antwort: %w", err)
	}
	p := answer.Product
	out := Product{Name: name(p.German, p.Name, p.Brands, p.Quantity), Tags: tags(p.Categories)}
	if out.Name == "" {
		return Product{}, ErrNotFound
	}
	if c.ours(p.Photo) {
		// Without a picture the name is still worth having.
		out.Photo, _ = c.get(ctx, p.Photo, maxPhoto)
	}
	return out, nil
}

func (c *Client) get(ctx context.Context, address string, limit int64) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", address, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", userAgent)
	res, err := c.http.Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode == http.StatusNotFound {
		return nil, ErrNotFound
	}
	if res.StatusCode != http.StatusOK {
		return nil, errors.New(res.Status)
	}
	data, err := io.ReadAll(io.LimitReader(res.Body, limit+1))
	if err == nil && int64(len(data)) > limit {
		err = errors.New("die Antwort ist zu groß")
	}
	return data, err
}

// ours is true for addresses of the database itself, so an entry cannot send the server elsewhere.
func (c *Client) ours(address string) bool {
	u, err := url.Parse(address)
	if err != nil {
		return false
	}
	return u.Scheme == "https" && strings.HasSuffix(u.Hostname(), ".openfoodfacts.org") || strings.HasPrefix(address, c.url+"/")
}

func (c *Client) allow(now time.Time) bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	for len(c.past) > 0 && now.Sub(c.past[0]) >= time.Minute {
		c.past = c.past[1:]
	}
	if len(c.past) >= perMinute {
		return false
	}
	c.past = append(c.past, now)
	return true
}

// name joins what tells two packages apart, such as "Spaghetti (Barilla, 500 g)".
func name(german, other, brands, quantity string) string {
	name := strings.Join(strings.Fields(german), " ")
	if name == "" {
		name = strings.Join(strings.Fields(other), " ")
	}
	if name == "" {
		return ""
	}
	brand, _, _ := strings.Cut(brands, ",")
	var extra []string
	for _, part := range []string{brand, quantity} {
		part = strings.Join(strings.Fields(part), " ")
		if part != "" && !strings.Contains(strings.ToLower(name), strings.ToLower(part)) {
			extra = append(extra, part)
		}
	}
	if len(extra) > 0 {
		name += " (" + strings.Join(extra, ", ") + ")"
	}
	if r := []rune(name); len(r) > 200 {
		name = string(r[:200])
	}
	return name
}

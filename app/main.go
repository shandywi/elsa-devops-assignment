package main

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"log"
	"math/big"
	"net/http"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

var quotes = []string{
	"Progress is better than perfection.",
	"Small steps lead to big results.",
	"Consistency builds success.",
	"Never stop learning.",
	"Every challenge is an opportunity to grow.",
	"Focus on improvement, not comparison.",
	"Success starts with taking action.",
	"Great things take time.",
}

var quoteRequests = prometheus.NewCounter(
	prometheus.CounterOpts{
		Name: "quote_requests_total",
		Help: "Total number of requests to the quote endpoint.",
	},
)

var quoteRequestDuration = prometheus.NewHistogram(
	prometheus.HistogramOpts{
		Name: "quote_request_duration_seconds",
		Help: "Duration of quote requests in seconds.",
		Buckets: []float64{
			0.05, 0.1, 0.15, 0.25, 0.5, 1, 2, 5,
		},
	},
)

func healthHandler(w http.ResponseWriter, r *http.Request) {
	fmt.Fprintln(w, "OK")
}

func readyHandler(w http.ResponseWriter, r *http.Request) {
	fmt.Fprintln(w, "READY")
}

func simulateCPUWork(duration time.Duration) {
	deadline := time.Now().Add(duration)

	hash := sha256.Sum256([]byte("quote-api"))

	for time.Now().Before(deadline) {
		hash = sha256.Sum256(hash[:])
	}
}

func quoteHandler(w http.ResponseWriter, r *http.Request) {
	start := time.Now()

	quoteRequests.Inc()

	defer func() {
		quoteRequestDuration.Observe(
			time.Since(start).Seconds(),
		)
	}()

	simulateCPUWork(100 * time.Millisecond)

	index, err := rand.Int(rand.Reader, big.NewInt(int64(len(quotes))))
	if err != nil {
		log.Printf("Failed to generate random index: %v", err)
		http.Error(w, "Internal server error", http.StatusInternalServerError)
		return
	}

	quote := quotes[index.Int64()]

	w.Header().Set("Content-Type", "application/json")

	json.NewEncoder(w).Encode(map[string]string{
		"quote": quote,
	})
}

func main() {
	prometheus.MustRegister(
		quoteRequests,
		quoteRequestDuration,
	)

	http.HandleFunc("GET /healthz", healthHandler)
	http.HandleFunc("GET /readyz", readyHandler)
	http.HandleFunc("GET /api/quote", quoteHandler)
	http.Handle("GET /metrics", promhttp.Handler())

	log.Println("Quote API running on port 8080")

	// Plain HTTP is intentional for the local Kubernetes lab.
	// Production TLS termination is handled at the ingress layer.
	// nosemgrep: go.lang.security.audit.net.use-tls.use-tls
	log.Fatal(http.ListenAndServe(":8080", nil))
}

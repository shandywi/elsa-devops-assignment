package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestHealthHandler(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	recorder := httptest.NewRecorder()

	healthHandler(recorder, req)

	if recorder.Code != http.StatusOK {
		t.Errorf("Expected status 200, got %d", recorder.Code)
	}

	if strings.TrimSpace(recorder.Body.String()) != "OK" {
		t.Errorf("Expected body OK, got %q", recorder.Body.String())
	}
}

func TestReadyHandler(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/readyz", nil)
	recorder := httptest.NewRecorder()

	readyHandler(recorder, req)

	if recorder.Code != http.StatusOK {
		t.Errorf("Expected status 200, got %d", recorder.Code)
	}

	if strings.TrimSpace(recorder.Body.String()) != "READY" {
		t.Errorf("Expected body READY, got %q", recorder.Body.String())
	}
}

func TestQuoteHandler(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/api/quote", nil)
	recorder := httptest.NewRecorder()

	quoteHandler(recorder, req)

	if recorder.Code != http.StatusOK {
		t.Errorf("Expected status 200, got %d", recorder.Code)
	}

	if recorder.Header().Get("Content-Type") != "application/json" {
		t.Error("Expected application/json content type")
	}

	var response map[string]string

	if err := json.Unmarshal(recorder.Body.Bytes(), &response); err != nil {
		t.Fatalf("Invalid JSON response: %v", err)
	}

	found := false

	for _, quote := range quotes {
		if response["quote"] == quote {
			found = true
			break
		}
	}

	if !found {
		t.Errorf("Unexpected quote: %q", response["quote"])
	}
}

func TestCPUWork(t *testing.T) {
	duration := 100 * time.Millisecond
	start := time.Now()

	simulateCPUWork(duration)

	elapsed := time.Since(start)

	if elapsed < duration {
		t.Errorf("Expected at least %v, got %v", duration, elapsed)
	}

	t.Logf("Simulated workload duration: %v", elapsed)
}

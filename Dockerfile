
# Stage 1: Build application
FROM --platform=$BUILDPLATFORM golang:1.26.12-alpine AS builder

ARG TARGETOS
ARG TARGETARCH

WORKDIR /app

COPY app/go.mod app/go.sum ./

RUN go mod download

COPY app/ ./

RUN CGO_ENABLED=0 \
    GOOS=${TARGETOS} \
    GOARCH=${TARGETARCH} \
    go build \
    -mod=readonly \
    -trimpath \
    -ldflags="-s -w" \
    -o /out/quote-api .

# Stage 2: Runtime
FROM gcr.io/distroless/static-debian13:nonroot

WORKDIR /app

COPY --from=builder /out/quote-api /app/quote-api

USER 65532:65532

EXPOSE 8080

ENTRYPOINT ["/app/quote-api"]

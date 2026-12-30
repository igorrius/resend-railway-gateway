# The Go version is pinned to a patch release on purpose: Dependabot bumps it,
# CI reads it from here, and the commit is what makes Railway offer the update
# to existing template deployments.
FROM golang:1.27.5-alpine AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /out/app ./cmd/gateway

# The binary is static, so no libc/openssl is needed. Includes CA certificates.
FROM gcr.io/distroless/static-debian13:nonroot
COPY --from=builder /out/app /app
# SMTP listener (private network) and HTTP health/port (Railway $PORT).
EXPOSE 2525
EXPOSE 8080
USER nonroot:nonroot
# distroless has no shell/curl; use the built-in healthcheck subcommand.
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD ["/app", "healthcheck"]
ENTRYPOINT ["/app"]

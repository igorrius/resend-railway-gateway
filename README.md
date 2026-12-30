<p align="center"><img src="assets/logo.svg" alt="" width="96"></p>

# Resend Railway SMTP Gateway

[![CI](https://github.com/igorrius/resend-railway-gateway/actions/workflows/ci.yml/badge.svg)](https://github.com/igorrius/resend-railway-gateway/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

A small Go service that accepts mail over SMTP and sends it through the
[Resend](https://resend.com) HTTPS API.

Railway [blocks outbound SMTP](https://docs.railway.com/networking/outbound-networking)
on the Free, Trial and Hobby plans. If your app can only send mail over SMTP
(Vaultwarden, for example), run this gateway next to it: the app talks SMTP over
Railway's private network, and the gateway talks HTTPS to Resend.

```
your app ──SMTP, private network──▶ gateway ──HTTPS──▶ Resend API
```

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/qbyFiP?referralCode=6mpzOK&utm_medium=integration&utm_source=template&utm_campaign=generic)

## Deploy on Railway

1. Get an [API key](https://resend.com/api-keys) and verify your sender domain in Resend.
2. Click the button above and set `RESEND_API_KEY`.
3. Point your app at the gateway:

   | Setting | Value |
   | --- | --- |
   | Host | `<gateway-service-name>.railway.internal` |
   | Port | `2525` |
   | Encryption | none (no TLS or STARTTLS) |
   | User / password | `SMTP_USER` / `SMTP_PASS`, if AUTH is enabled |

> [!IMPORTANT]
> The template sets `SMTP_REQUIRE_AUTH=false`, so any service in the same Railway
> environment can send through the gateway. To require a login, set
> `SMTP_REQUIRE_AUTH=true` together with `SMTP_USER` and `SMTP_PASS`.
> Never expose the SMTP port publicly: the connection is not encrypted.

To deploy your own copy with the [Railway CLI](https://docs.railway.com/cli),
create a project and a service, then:

```bash
railway variable set RESEND_API_KEY=your_key
railway variable set SMTP_USER=your_user
railway variable set SMTP_PASS=your_password
railway up
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `RESEND_API_KEY` | | **Required.** Resend API key. |
| `SMTP_REQUIRE_AUTH` | `true` | Require SMTP AUTH PLAIN. The Railway template sets it to `false`. |
| `SMTP_USER`, `SMTP_PASS` | | Credentials for clients. **Required** while AUTH is enabled. |
| `ALLOWED_FROM_DOMAINS` | any | Comma-separated sender domains to accept, e.g. `example.com,mail.example.com`. |
| `SMTP_LISTEN_ADDR` | `:2525` | SMTP address or bare port. |
| `HEALTH_ADDR` | `:8080` | Health server address. `PORT`, which Railway can inject, takes precedence. |
| `SEND_TIMEOUT_SECONDS` | `15` | Time limit for one message, retries included. |
| `SEND_MAX_RETRIES` | `3` | Retries after a temporary Resend failure. |
| `LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARN` or `ERROR`. |

If a required variable is missing, the service logs the reason and exits.

## Behavior

- **Messages:** plain text, HTML, multipart, attachments (including inline), CC,
  BCC, Reply-To and custom headers.
- **Recipients:** only SMTP recipients (`RCPT TO`) receive the message. Those not
  listed in its `To` or `Cc` header are sent as BCC. If a message has several
  hidden recipients and no visible one, `To` is set to the sender, because Resend
  requires it, so the sender gets a copy.
- **Sender:** taken from the SMTP envelope (`MAIL FROM`), not from the `From` header.
- **Retries:** `429`, `5xx` and network errors are retried with exponential
  backoff, honoring `Retry-After`.
- **SMTP replies:** `451` if the failure is temporary and the client should try
  again, `554` if the message was rejected, `550` if the sender domain is not
  allowed, `502` if the client has not authenticated.
- **Logs:** message ID, sender, recipient domains, Resend ID, latency and
  outcome. Never the body or full recipient addresses. JSON on Railway, plain
  text locally.
- **Health:** `GET /health` returns `200` when the service is ready.
- **Shutdown:** on `SIGTERM` the service stops accepting connections and finishes
  sending messages in progress, for up to 30 seconds.

### Known limitations

- Each message is held in memory in full, and there is no size limit on the SMTP side.
- There is no TLS on the SMTP listener.

## Run locally

With Go 1.27 or later:

```bash
export RESEND_API_KEY=your_key SMTP_USER=user SMTP_PASS=pass
make run
```

Or with Docker:

```bash
docker build -t resend-railway-gateway .
docker run --rm -p 2525:2525 -p 8080:8080 \
  -e RESEND_API_KEY=your_key -e SMTP_USER=user -e SMTP_PASS=pass \
  resend-railway-gateway
```

Check it and send a test message with [swaks](https://github.com/jetmore/swaks):

```bash
curl -f http://localhost:8080/health
swaks --server localhost:2525 --auth PLAIN --auth-user user --auth-password pass \
  --from you@your-verified-domain.com --to someone@example.com \
  --header "Subject: Test" --body "Hello from the gateway"
```

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Exits at startup with `config_load_failed` | The `error` field names the missing variable. |
| `502 Please authenticate first` | The client must log in with `SMTP_USER` and `SMTP_PASS`. |
| `550 sender domain not allowed` | Add the domain to `ALLOWED_FROM_DOMAINS`. |
| `554 message rejected` | See `send_failed` in the logs. Common causes are an invalid API key or a sender domain not verified in Resend. |
| `451 temporary failure` | Resend was unavailable, rate-limited the request or timed out. The client should retry; raise `SEND_TIMEOUT_SECONDS` if it keeps happening. |

## Development

```bash
make build   # build bin/resend-railway-gateway
make test    # tests with the race detector and coverage
make vuln    # known vulnerabilities (govulncheck)
make bench   # benchmarks
```

```
cmd/gateway               entry point: SMTP and health servers, shutdown
internal/domain           email model, interfaces, error types
internal/app              validates, sends and logs a message
internal/adapters/smtp    SMTP server, AUTH, MIME parsing
internal/adapters/resend  Resend client with retries
internal/adapters/health  /health endpoint
internal/config           environment variables
internal/logging          log setup
```

Before opening a pull request, run `gofmt -s -w .` and `make test`.

### Updates

Dependabot opens weekly pull requests for Go modules, the Go version in the
`Dockerfile` and GitHub Actions, plus separate ones for security fixes. The
weekly Maintenance workflow opens an issue if `main` has known vulnerabilities or
a module has a new major version.

Railway builds the template from `main`. New deployments get the latest commit;
existing ones are offered the update in their Railway project.

## License

[Apache 2.0](LICENSE)

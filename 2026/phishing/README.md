# GoPhish Setup

A guide to run a local phishing-simulation using GoPhish is the main tool in use.


> NOTE: This setup is only for demo purpose for cybersecurity professionals and is not intended
> to encourage anyone to perform harmful activities. Any use of this tool, even as a simulation
> for awareness, requires explicit approval from relevant organization/teams.

---

## Architecture

[GoPhish](https://getgophish.com/) is a free, open-source phishing framework used by red teams
and by defenders for **authorized** simulations. Its components are:

- **Admin server**: the dashboard to manage to campaign running on port `:3333`.
- **Phishing server**: serves `landing pages` and handles `tracking` (opens, clicks, submits),
  on `:80`/`:443` (mapped to `:8080` in our local stack). This is the surface victims touch.
- **Backing store:**: Database for persistence. SQLite by default.

### Terms

| Object | What it is |
|--------|------------|
| Sending Profile | SMTP relay config (host, creds, TLS, custom headers) |
| Landing Page | the served HTML, redirect URL |
| Email Template | the lure; supports Go-template variables (below) and attachments |
| Group (Users & Groups) | recipient list; each recipient gets a unique tracking id (`RId`) |
| Campaign | binds Template + Landing Page + Sending Profile + Group + phish URL, then launches |


### Templating

Go `text/template`, usable in the email body, subject, and landing page): Some useful variables are:
- `{{.URL}}`: per-recipient tracked link, carries `?rid=<token>`,
- `{{.Tracker}}`: (1×1 open pixel → `/track?rid=…`),
- `{{.TrackingURL}}`
- `{{.RId}}`
- `{{.BaseURL}}`
- `{{.From}}`
- Recipient fields: `{{.FirstName}} {{.LastName}} {{.Email}} {{.Position}}`.

### Scripting
Everything the UI does is exposed under `/api/*`, authenticated with a per-user API key.
Campaigns, templates, and groups can be fully scripted.

### Links:
- Website: [getgophish.com](getgophish.com)
- [GoPhish - Github](github.com/gophish/gophish/)
· [GoPhish documentation](docs.getgophish.com)


---

## Simulation

## Configuration
This repo ships a ready-to-run Docker stack so the demo email actually arrives in a local inbox
(via `Mailpit`, a mail catcher/SMTP sink).

Files provided:
- `docker-compose.yml`: runs `gophish` + `mailpit` + a logging `phish-proxy`, hardened, on an
  isolated bridge network
- `gophish/config.json`: makes GoPhish reachable from the host and persists its DB in a volume
- `nginx/phish-proxy.conf`: the reverse-proxy config that access-logs the phish server's IOCs
- `demo-assets/landing-page.html`: a fictional login page (import as the Landing Page)
- `demo-assets/email-template.html`: the AI lure with the `{{.URL}}` tracking link

### Important changes
The shipped `gophish/config.json` is what makes this work headlessly:

- `listen_url: 0.0.0.0` so the servers are reachable from the host across Docker's network boundary.
- `db_path: /data/gophish.db`: So that campaign history survives `docker compose down`
- The service overrides the image entrypoint with `command: ["./gophish"]` to
  skip the image's `run.sh` wrapper (it loops on a MySQL readiness check that never passes with
  SQLite), and runs as `user: root` so it can create the DB in the root-owned volume.
- Apple Silicon: uncomment `platform: linux/amd64` to run the amd64 image emulated.

### Start the stack
In the root directory, run:

```sh
docker compose pull        # fetch images
docker compose up -d        # start GoPhish + Mailpit
```

> **Apple Silicon note:** if `docker compose pull` says the `gophish/gophish` image has no arm64
> variant, open `docker-compose.yml` and uncomment the `# platform: linux/amd64` line under the
> `gophish` service, then re-run `docker compose up -d` (it runs emulated — fine for a demo).

### Get the admin password and log in
On first run GoPhish prints a random admin password to its logs:

```sh
docker compose logs gophish | grep -i "password"
```

Then open `https://127.0.0.1:3333`, accept the self-signed-cert warning, and log in as `admin`
with that password. Set a new password when prompted.

### Local Inbox

Mailpit's inbox UI is at `http://localhost:8025`.

### Campaign
1. `Sending Profile` → for a local demo point it at a local mail catcher (Mailpit/MailHog),
   in a real campaign this is is SMTP relay.
   - Name: `Local Mailpit`
   - From: `IT Support <it-support@company-helpdesk.example>`
   - Host: `mailpit:1025`  (the compose service name — reachable on the internal network)
   - Username / Password: leave blank · leave TLS off · **Send Test Email** should appear in Mailpit.
2. `Landing Pages → New Page → Import Site` → paste `demo-assets/landing-page.html`.
   Tick `Capture Submitted Data`, and `Capture Passwords`. Set the redirect to a harmless URL like `https://example.com`.
3. `Email Templates → New Template → Import Email` (or paste HTML) → use
   `demo-assets/email-template.html`. Subject: `Action Required: Your Mailbox Is Almost Full`.
   The "Verify my account" button already contains `{{.URL}}` so clicks are tracked.
4. `Users & Groups` → add `one fake recipient` (e.g. `alex@demo.example`) — a fictional target
   only.
5. `Campaigns → New Campaign`
   - Template / Landing Page / Sending Profile: the ones above
   - **URL:** `http://localhost:8080`  (so the link in the caught email resolves to the phish server)
   - Group: your fake group → **Launch**.
6. In `Mailpit (http://localhost:8025)`, open the lure email and play victim
7. Check GoPhish Campaign dashboard for captured credentials

### Scripted Campaign

Instead of the UI you can drive the API from the host.  Refer to `./run-campaign.sh`


## Verify the stack
Run this after any change to `docker-compose.yml`:

```sh
# 1) Compose parses and the spec keys (cap_drop, cpus, healthcheck, depends_on) are valid
docker compose config -q && echo "OK: compose valid"

# 2) Bring it up
docker compose up -d

# 3) Confirm state: mailpit should be "(healthy)", gophish and phish-proxy "Up"
docker compose ps

# 4) Prove GoPhish actually started (i.e. it bound :80 despite cap_drop: [ALL] + NET_BIND_SERVICE)
docker compose logs gophish | grep -i "please login with the username admin and the password"

# 5) Prove the proxy logs the IOCs: hit the phish server through nginx, then read its log
curl -s "http://localhost:8080/?rid=demo123" -o /dev/null
docker compose logs phish-proxy | tail -3        # expect a line containing rid="demo123"
```
### Teardown
```sh
docker compose down       # stop, keep the DB (campaign history persists)
docker compose down -v    # stop and wipe the DB volume for a clean slate
```

## Troubleshooting
- Mailpit never goes `(healthy)` (so GoPhish never starts — it `depends_on: service_healthy`):
  The healthcheck uses busybox `wget` against `http://localhost:8025/api/v1/info`. If your Mailpit
  image lacks `wget` or that path differs, swap the `test:` line for the web root, e.g.
  `["CMD", "wget", "-q", "-O", "-", "http://localhost:8025/"]`, or drop the healthcheck and change
  GoPhish's `depends_on` to `condition: service_started`.
- GoPhish logs a `:80` bind/permission error: That means `cap_drop: [ALL]` removed the bind
  capability — confirm `cap_add: [NET_BIND_SERVICE]` is present on the `gophish` service (it lets the
  root process bind the privileged port). As a fallback, remove the `cap_drop`/`cap_add` pair.


### Ports reference
| URL | What |
|-----|------|
| https://127.0.0.1:3333 | GoPhish admin dashboard **+ REST API** (self-signed TLS) |
| http://localhost:8080 | `phish-proxy` (nginx) → GoPhish phish server (landing pages, `/track`, `/report`) |
| http://localhost:8025 | Mailpit inbox (view "delivered" mail) + REST API |
| smtp `mailpit:1025` | Mailpit SMTP sink (set in the Sending Profile) |
| *(internal)* `gophish:80` | GoPhish phish server: reachable only inside the `phishdemo` network |

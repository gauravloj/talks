# Anatomy of a Phish — GoPhish → AiTM, End to End (2026)

### Google Slides outline · ~50 minutes · cybersecurity / blue-team audience (working familiarity assumed)

> **How to use this file:** Each slide below has a **title**, **on-slide content** (keep bullets
> short on the actual slide — 4–6 words each), and **Speaker notes** (what you say out loud).
> In Google Slides: create a blank deck, then for each slide paste the title into the title box,
> the bullets into the body, and the speaker notes into the "Speaker notes" panel at the bottom
> (View → Show speaker notes). Anywhere you see **[CUSTOMIZE]**, replace it with your org's real
> details before presenting. Anywhere you see **[VISUAL]**, add a screenshot, diagram, or graphic.
>
> **Audience:** security engineers, SOC/IR, red/blue/purple team, IT admins — people fluent in
> email auth, MFA, and the attack lifecycle. No plain-English analogies; we walk the real chain.
>
> **Framing:** the deck follows one campaign end-to-end against a fictional target — *Alex in
> Finance* on Microsoft 365 with MFA behind a secure email gateway (SEG). Every offensive stage is
> mapped to **MITRE ATT&CK** and paired with the defensive control that breaks it. GoPhish is the
> spine (credential harvesting); we extend to an **AiTM reverse proxy** where MFA is in scope,
> because GoPhish alone captures only static credentials and cannot defeat MFA.
>
> **Ethics:** everything demonstrable here is a **controlled, authorized simulation** with fictional
> data (see `gophish-setup-guide.md`). We describe offensive tradecraft to defend against it — never
> to run it against anyone you're not explicitly authorized to test.
>
> **Pacing:** ~1.5 min per slide. 32 slides ≈ 50 min including the demo and Q&A.

---

## Slide 1 — Title

**Anatomy of a Phish: GoPhish → AiTM, End to End**
Walking the full attack chain against an MFA-protected employee — and breaking it at every link

- Presented by [CUSTOMIZE: Name / Team]
- [CUSTOMIZE: Date]

> Speaker notes: Frame the session. This isn't awareness 101 — we're dissecting a real 2026
> credential-phishing campaign the way an operator would build it, then mapping each stage to the
> control that stops it. The through-line is one fictional target, Alex in Finance, on M365 + MFA
> behind a SEG. We'll see exactly where a classic credential-harvest campaign (GoPhish) hits the MFA
> wall, and how an adversary-in-the-middle proxy walks straight through it. Everything shown is a
> controlled, authorized simulation with fictional data.

---

## Slide 2 — Agenda

- Threat model & attacker economics (2026)
- The kill chain, mapped to MITRE ATT&CK
- Full chain: recon → infra → delivery → capture → AiTM → post-ex → impact
- Live-ish demo: GoPhish + Mailpit, safe & local
- Defense-in-depth: which control breaks which link

> Speaker notes: Set expectations. First a short threat-model grounding, then we spend most of the
> time on the chain itself — one stage per slide, attacker action plus the paired defense. The demo
> in the middle is a safe local GoPhish + Mailpit stack (no mail leaves the box). We close on the
> defensive synthesis: phishing-resistant auth, detection engineering, and IR for a confirmed AiTM
> compromise. Interrupt with questions — this crowd will have good ones.

---

## Slide 3 — Threat model: why phishing still wins in 2026

- Human element in the vast majority of breaches
- Credential phishing = cheapest path to initial access
- AI collapsed lure cost and quality to ~zero
- **The real shift: AiTM defeats push/OTP MFA at scale**

> Speaker notes: Phishing endures because it targets identity, not infrastructure — and identity is
> the perimeter now. **[CUSTOMIZE: insert a current, cited stat — e.g. Verizon DBIR human-element /
> phishing figure, or an M365 AiTM campaign volume stat — verify before presenting.]** The headline
> for a technical audience: legacy MFA (push, TOTP, SMS OTP) is no longer a backstop against a
> competent phisher. AiTM proxies relay the entire authentication, including the second factor, and
> exfiltrate the session cookie. The only categorical fix is phishing-resistant auth — we'll get
> there. Everything before that is defense-in-depth to raise cost and buy detection time.

---

## Slide 4 — Attacker economics & the commoditization stack

- **PhaaS** kits, AiTM-as-a-service, bulletproof hosting
- GoPhish: free, open-source campaign framework
- AI lures: fluent, personalized, multilingual, instant
- Look-alike domains + Let's Encrypt = pennies

> Speaker notes: The barrier to entry has collapsed on every axis. Phishing-as-a-Service sells
> turnkey AiTM kits with pre-built phishlets and hosted infra on subscription. GoPhish — which we'll
> use as our reference framework — is legitimate open-source tooling built for red teams and
> authorized simulations; the same capability in the wrong hands runs a real campaign. Domains cost a
> few dollars, TLS is free via Let's Encrypt, and AI removes the last friction (writing). Point:
> sophistication is no longer gated by skill or budget — it's push-button. That reframes the defender's
> job from "stop clever attackers" to "assume industrialized attempts and engineer resilient identity."

---

## Slide 5 — The kill chain we'll follow (ATT&CK-mapped)

- **Recon** (TA0043) → **Resource Dev** (TA0042)
- **Initial Access: Phishing** (T1566) → **Credential Access** (T1056/T1111)
- **Persistence** (T1098) → **Collection / Impact** (T1114 / BEC)
- Meet the target: *Alex, Finance, M365 + MFA, behind a SEG*

> Speaker notes: This is the map for the rest of the deck. We move left-to-right through the lifecycle:
> reconnaissance and resource development (infrastructure), initial access via phishing (T1566),
> credential access — and specifically **T1111 Multi-Factor Authentication Interception** once AiTM
> enters — then persistence (T1098 account manipulation, T1114 email collection, mailbox rules), and
> impact (BEC, wire fraud). Our target profile is deliberately realistic: Alex in Finance, M365
> identity, MFA enrolled (push + TOTP), inbound mail filtered by a SEG. Every slide from here names
> the ATT&CK technique and the control that disrupts it.

---

## Slide 6 — Stage 1: Reconnaissance / OSINT (TA0043)

- Email-format enumeration + LinkedIn org mapping
- Breach corpora / combolists for valid addresses & reused creds
- Harvesters (hunter.io-style), scraped titles, reporting lines
- Recon the target's **DMARC/SPF** posture and mail stack

> Speaker notes: No packets against the target yet — this is all passive. The operator derives the
> email schema (`first.last@`, `flast@`), enumerates Finance staff and the reporting chain from
> LinkedIn, and pulls valid addresses and password-reuse candidates from breach corpora. They also
> fingerprint the mail stack (MX, SEG vendor via headers) and read the target's **published DMARC/SPF
> records** to learn how aggressively their own spoofed mail will be filtered. *Defense:* attack-surface
> reduction — minimize org-chart exposure, monitor breach data for your domains (HIBP/enterprise
> feeds), and recognize that your outbound DMARC posture is itself recon the adversary reads.

---

## Slide 7 — Stage 2: Infrastructure / Resource Development (TA0042)

- Look-alike domains: typo-, combo-, homoglyph-squats
- Let's Encrypt TLS → valid padlock, no cert warning
- Redirectors + disposable VPS; categorized/aged domains
- **Defense:** CT-log & brand monitoring, NRD blocking

> Speaker notes: The operator registers a plausible sending/landing domain — `company-helpdesk.example`,
> a combosquat, or an IDN homoglyph. Free Let's Encrypt certs mean the phishing page shows a valid
> padlock; "check for HTTPS" advice is dead. They front the phish server with redirectors and host on
> disposable VPS or compromised infra, sometimes buying aged/categorized domains to dodge reputation
> filters. *Defense:* subscribe to **Certificate Transparency log monitoring** for look-alikes of your
> brand (certs for new squats show up in CT before the campaign launches), run brand-abuse monitoring,
> and block/gray newly-registered domains at the proxy/SEG. This is one of the highest-signal, lowest-
> noise detections you can stand up.

---

## Slide 8 — Stage 3: Sending infra & deliverability

- SMTP relay + dedicated sending domain, IP/domain warm-up
- Attacker aligns **SPF + DKIM** on *their own* domain to pass DMARC
- Inbound target **DMARC p=reject** stops exact-domain spoofs — not look-alikes
- **Defense:** enforce DMARC, SEG auth checks, anti-spoof + display-name rules

> Speaker notes: Deliverability is an engineering problem the attacker solves properly. They don't
> spoof your exact domain if you publish `p=reject` — instead they send from a look-alike domain they
> control and correctly configure SPF and DKIM on it, so their mail passes DMARC *for their domain*
> and lands clean. Warm-up builds IP/domain reputation so the first thousand mails aren't junked.
> *Defense:* publish and **enforce inbound DMARC (p=reject) with alignment** to kill exact-domain
> spoofing; layer SEG anti-spoofing, external-sender banners, display-name impersonation rules, and
> look-alike-domain detection to catch the cousin-domain case DMARC can't. Note the asymmetry: DMARC
> protects *your domain from being spoofed*, it does not stop a domain the attacker legitimately owns.

---

## Slide 9 — Stage 4: GoPhish architecture (the framework)

- Two listeners: **admin `:3333` (HTTPS)** vs **phish server `:80/8080`**
- Four objects: Sending Profile · Landing Page · Email Template · Groups→Campaign
- Tracking: `{{.URL}}`, `{{.Tracker}}` pixel, per-recipient `{{.RId}}`
- **Defense:** know the tool → know the IOCs

> Speaker notes: GoPhish is worth understanding precisely because both red and blue use it. Two
> network surfaces: the **admin dashboard on `:3333`** (self-signed HTTPS, operator-only) and the
> **phishing server** (landing pages + click/submit tracking, `:80` in prod, `:8080` in our local
> stack). A campaign is assembled from four objects — a **Sending Profile** (SMTP), a **Landing Page**
> (the cloned form, with *Capture Submitted Data* toggled), an **Email Template** (the lure), and a
> **Group** of recipients wired into a **Campaign**. Tracking is templated: `{{.URL}}` is the
> per-recipient tracked link, `{{.Tracker}}` is the open-pixel, and `{{.RId}}` is the recipient token
> in the URL. *Defense:* those are your IOCs — default GoPhish URL/tracker patterns and the `rid`
> parameter are detectable in proxy/mail logs. **[VISUAL: annotated GoPhish admin UI from the local
> stack.]**

---

## Slide 10 — Stage 5: Lure generation with AI (T1566)

- Describe the pretext in plain language → fluent, on-brand email in seconds
- Personalization: manager's name, real project, corporate tone, any language
- "Mailbox almost full — verify to free space" (see `ai-lure-demo-script.md`)
- **Defense:** judge by **request + destination**, never grammar

> Speaker notes: This is the content-generation step — and it's why "look for typos" is retired. Using
> the prompt in `ai-lure-demo-script.md`, an operator asks a general chatbot for a short, urgent-but-
> professional IT notice and gets clean, corporate copy in under a minute, trivially personalized with
> recon (Alex's manager, a live project) and translatable to any language. Our reference lure is the
> classic "mailbox at 95% — verify to free space." *Defense:* the durable signals are the **unexpected
> action** (a login/verify request you didn't initiate) and the **destination** (the look-alike domain),
> not writing quality. Keep any live demo of this sanitized and labeled "SIMULATED — FOR TRAINING."
> **[VISUAL: the prompt → generated email, from the demo script.]**

---

## Slide 11 — Stage 6: Delivery & evasion

- SEG bypass: URL-shortener/redirector chains, reputable-host abuse
- Evasion: CAPTCHA / geo / device gating, sandbox detection, HTML smuggling
- **Quishing:** QR codes to move the victim onto an unmanaged phone
- **Defense:** detonation/sandboxing, click-time URL rewriting, RBI, MDM on mobile

> Speaker notes: Getting past the SEG is its own discipline. Operators hide the final URL behind
> redirector chains and abuse reputable hosts (cloud storage, form builders, open redirects) so the
> first-hop link looks clean. They gate the phish behind **CAPTCHA, geofencing, and device checks** so
> automated scanners and sandboxes get a benign page while the human victim gets the real one — this
> defeats naive URL-detonation. **HTML smuggling** reconstructs the payload client-side to dodge content
> inspection. **Quishing** (QR in the email or a PDF) deliberately shifts the victim to a personal phone
> outside managed controls. *Defense:* real detonation with evasion-aware sandboxes, **click-time URL
> rewriting/rewrite-and-check**, remote browser isolation for risky categories, and MDM/mobile threat
> defense so the phone isn't a soft flank.

---

## Slide 12 — Stage 7: Credential capture with GoPhish (T1056.003)

- Cloned login form; *Capture Submitted Data* → creds to the dashboard
- Timeline fires: **Email Sent → Opened → Clicked → Submitted Data**
- **Hard limit: GoPhish captures *static* creds — it cannot defeat MFA**
- **Defense:** MFA everywhere raises the floor — and forces the attacker to escalate

> Speaker notes: The victim clicks `{{.URL}}`, lands on a pixel-perfect clone, and submits. With
> *Capture Submitted Data* enabled, GoPhish records the username and password and the campaign timeline
> advances to **Submitted Data**. Critical technical point for this audience: **this is where classic
> credential harvesting stops.** GoPhish captures a static secret at a point in time. If the target has
> MFA, that password alone won't complete a login — the attacker replays it and gets challenged. So
> *Defense here is MFA itself*: it neutralizes pure credential-harvest campaigns and is exactly why the
> ecosystem moved to AiTM. Which is the next slide. **[VISUAL: fake login page + GoPhish results row
> showing captured fake creds.]**

---

## Slide 13 — Stage 8: Defeating MFA with AiTM (T1111 / T1557)

- Reverse proxy (**Evilginx / Modlishka / Muraena**) sits inline
- Relays the *real* login in real time — user completes MFA against the true IdP
- Proxy captures creds **and steals the authenticated session cookie/token**
- Attacker imports the cookie → **authenticated without ever touching MFA**

> Speaker notes: This is the pivot that makes 2026 phishing dangerous even with MFA on. An
> **adversary-in-the-middle** proxy — Evilginx being the reference implementation, using "phishlets"
> that mirror the target IdP — sits between the victim and the *real* Microsoft/Okta/Google login. The
> victim authenticates for real, MFA prompt included, against the genuine service. Because the proxy is
> inline, it harvests the credentials **and, crucially, the post-authentication session cookie/bearer
> token** the IdP issues. The attacker replays that cookie and is inside as a fully authenticated,
> MFA-satisfied session — MFA was completed, just not by them, and the token doesn't care. *Defense:*
> **phishing-resistant MFA (FIDO2/WebAuthn/passkeys)** breaks this categorically — the challenge is
> cryptographically bound to the real origin, so the proxy's domain can't satisfy it. Also: **token
> binding**, short token lifetimes, and **conditional access** (compliant device / managed network)
> that a raw stolen cookie can't meet. Note for the demo: we **describe** AiTM architecturally with a
> diagram — we do **not** stand up Evilginx live; the recordable demo stays GoPhish. **[VISUAL: AiTM
> data-flow diagram — victim ↔ proxy ↔ real IdP, cookie exfil highlighted.]**

---

## Slide 14 — GoPhish vs AiTM: what actually gets stolen

- **GoPhish:** static username + password → **blocked by MFA**
- **AiTM:** live creds **+ session token** → **MFA-satisfied session**
- Password reset ≠ remediation for AiTM (token still valid)
- **Defense:** phishing-resistant auth + **session revocation**, not just resets

> Speaker notes: Make the distinction explicit because it changes both offense and IR. Credential
> harvesting steals a reusable secret that MFA gates. AiTM steals a *live authentication artifact* that
> has already cleared MFA — a bearer token that grants access on its own. The IR consequence is the one
> people get wrong: **resetting the password does not remediate an AiTM compromise** — the stolen
> session cookie remains valid until it expires or is explicitly revoked. Remediation means **revoke
> sessions/refresh tokens** (e.g. revoke sign-in sessions, invalidate refresh tokens), then reset. We'll
> return to this in the IR playbook. **[VISUAL: side-by-side — "what the attacker walks away with."]**

---

## Slide 15 — DEMO: safe, local GoPhish + Mailpit

**One-command stack — nothing leaves the box.**

- `docker compose up -d` → GoPhish + Mailpit, bound to `127.0.0.1`
- Watch the timeline: **Sent → Clicked → Submitted Data**
- Fictional target, fake creds, `*.example` domains only

> Speaker notes: The recordable centerpiece. Per `gophish-setup-guide.md` (Part A-Docker), the repo
> ships a local stack: **GoPhish admin `https://127.0.0.1:3333`**, **phish server `http://localhost:8080`**,
> and **Mailpit `http://localhost:8025`** as the SMTP sink so the lure "arrives" in a local inbox and
> nothing hits the internet. Flow to show: launch the campaign, open the mail in Mailpit, click
> **Verify my account** (`{{.URL}}`), submit **fake** creds into the fictional login page, then watch
> the GoPhish dashboard advance to **Submitted Data** with the captured fake data. Everything is
> fictional (`alex@demo.example`, `FakePassw0rd!`). Prefer the pre-recorded 60–90s clip; keep the live
> stack as fallback. Reminder: this demonstrates credential *harvesting* — AiTM stays on the diagram in
> Slide 13, not stood up here. **[VISUAL: play pre-recorded demo, OR walk the stills on the prior
> slides.]**

---

## Slide 16 — Stage 9: Post-exploitation & persistence (T1098 / T1114)

- Replay session → **OAuth illicit-consent** grant for durable access
- **Inbox rules** to auto-hide replies / exfil mail; register attacker MFA method
- Enumerate Graph/mailbox, pivot to internal recon
- **Defense:** app-consent governance, risky-sign-in, session revocation, MFA-registration alerts

> Speaker notes: With a live session the operator establishes durable access that survives the stolen
> cookie's expiry. Common moves on M365: grant an **illicit OAuth consent** to an attacker app for
> offline Graph access (persistence that a password reset won't touch), create **inbox rules** that
> auto-delete or forward security/reply mail to stay quiet, and **enroll their own MFA method** so they
> can re-authenticate later. Then they enumerate the mailbox and Graph for the next pivot. *Defense:*
> **app-consent governance** (admin-consent workflow, block unverified publishers), **risk-based
> conditional access** and impossible-travel/anomalous-sign-in detection, **automatic session/token
> revocation** on risk, and **alerting on new MFA-method registration** and suspicious inbox-rule
> creation — these are among the highest-value M365 detections you can enable today.

---

## Slide 17 — Stage 10: Objective & impact — BEC / fraud (T1114 / T1534)

- Internal phishing from Alex's **trusted mailbox** (implicit trust, no SEG on internal)
- **BEC:** invoice redirection, bank-detail changes, gift-card runs
- Data theft: finance records, contracts, PII
- **Defense:** out-of-band verification, payment-change controls, DLP

> Speaker notes: The payoff. From inside Finance, the operator sends **internal** phishing from a
> genuinely trusted mailbox — internal mail often skips SEG inspection and carries implicit trust, so
> lateral spread is efficient and hard to spot. The money objective is **BEC**: redirect an invoice,
> change vendor bank details, or run gift cards, always with urgency + secrecy to short-circuit
> verification. Data theft (finance records, contracts, PII) runs in parallel. *Defense:* mandatory
> **out-of-band verification** for any payment or bank-detail change (call a known number, not the one
> in the email), **dual-approval payment controls**, DLP on sensitive egress, and internal-sender
> anomaly detection. The BEC layer is where the largest financial loss actually lands — controls here
> are worth their weight.

---

## Slide 18 — The operator's console (and the defender's twin)

- Real-time board: who **opened / clicked / submitted**, per recipient
- Attacker triages the hottest targets; defender measures the same events
- Same tool, opposite intent — **authorization is the only line**
- **Defense:** run *your own* authorized sims to baseline click & report rates

> Speaker notes: Close the offensive loop by showing the dashboard from the attacker's seat — a live
> scoreboard of opens, clicks, and submissions per recipient, letting them focus on the warmest targets
> in real time. Then flip it: this is the *identical* instrument a blue team uses for **authorized**
> simulations to baseline behavior. The only thing separating red from black is written authorization.
> That's the bridge to our defensive program — we can and should run this against ourselves, ethically,
> to measure and improve. **[VISUAL: GoPhish campaign results/timeline view.]**

---

## Slide 19 — Chain recap: one control per link

- Recon → ASR, breach monitoring · Infra → CT-log/NRD blocking
- Deliverability → DMARC enforce, SEG · Delivery → detonation, RBI, click-time
- Capture → MFA · **AiTM → phishing-resistant MFA** · Post-ex → CA + revocation
- **No single control is complete — depth is the strategy**

> Speaker notes: Compress the whole chain into a defense-in-depth picture: every stage has a control
> that raises cost or creates detection, and the attacker has to beat *all* of them in sequence. Two
> stand out as categorical rather than incremental: **DMARC enforcement** removes exact-domain spoofing
> outright, and **phishing-resistant MFA removes AiTM outright.** The rest — CT-log monitoring, NRD
> blocking, detonation, RBI, conditional access, session revocation, out-of-band payment verification —
> are the layers that catch what the categorical controls don't, and buy the SOC time to detect and
> respond. The empowering message for defenders: the chain is long, and you get to break it at any
> link. **[VISUAL: the kill chain with a control badge on each stage.]**

---

## Slide 20 — Deep dive: phishing-resistant authentication

- **FIDO2 / WebAuthn / passkeys** — origin-bound, unphishable by AiTM
- Why it works: challenge is cryptographically tied to the *real* domain
- Layer: hardware keys for admins, number-matching as interim, kill legacy MFA
- **Defense:** conditional access requiring phishing-resistant methods for sensitive roles

> Speaker notes: This is the single most important defensive slide, so spend time here. **FIDO2/WebAuthn**
> binds the authentication assertion to the **origin** — the browser will only release the credential to
> the exact domain it was registered for. An AiTM proxy on `login.company-helpdesk.example` therefore
> *cannot* satisfy the challenge no matter how perfectly it relays everything else; the cryptography
> refuses. Passkeys bring the same guarantee to a usable form factor. Roadmap: hardware security keys or
> platform passkeys for admins and high-value roles now, **number-matching** as a stopgap over push/OTP,
> and a plan to **retire SMS OTP and simple push** which AiTM eats for breakfast. Enforce via
> conditional access: sensitive apps require a phishing-resistant method. If you take one action from
> this talk, make it this.

---

## Slide 21 — Detection engineering: signals worth wiring

- **CT logs** for brand look-alikes; NRD + look-alike-domain proxy blocks
- Inbound **DMARC RUA/RUF** reports; GoPhish default URL/`rid` patterns
- AiTM tells: **impossible travel, token replay, sign-in from new ASN post-phish**
- New MFA-method registration + anomalous inbox-rule creation alerts

> Speaker notes: Turn the chain into detections. High-signal, low-noise wins: **Certificate
> Transparency monitoring** flags look-alike domains at cert-issuance, often before launch; **DMARC
> aggregate/forensic reports** reveal who's spoofing you and expose your own gaps. Know the **GoPhish
> default artifacts** (URL structure, the `rid` parameter, the tracker pixel) for hunting in proxy/mail
> logs. For AiTM specifically, the durable behavioral signals are on the *identity* side, not the
> email: **session-token replay from a new ASN/geo shortly after a login**, impossible travel, and
> post-compromise actions — **new MFA method registered** and **inbox rules that hide replies**. Wire
> these into automated response (revoke session, disable rules, force re-auth). **[CUSTOMIZE: map these
> to your SIEM/XDR content.]**

---

## Slide 22 — IR playbook: confirmed AiTM compromise

1. **Revoke sessions/refresh tokens first** — the stolen cookie is the live threat
2. **Reset credentials + re-register MFA** (assume the method was tampered)
3. **Hunt persistence:** OAuth grants, inbox rules, forwarding, added MFA
4. **Scope blast radius:** internal phishing sent, mailbox access, downstream BEC
5. **Report early — no blame; speed limits damage**

> Speaker notes: This is the slide that saves the org money, so deliver it precisely. The number-one
> mistake in AiTM response is resetting the password and calling it done — **the stolen session token
> is still valid until revoked**, so the attacker keeps their access. Order matters: **revoke sign-in
> sessions / invalidate refresh tokens first**, then reset creds and re-register MFA (assume the
> attacker enrolled or altered a method). Then hunt the persistence they likely planted — **illicit
> OAuth grants, inbox/forwarding rules, added MFA methods** — and scope the blast radius: what internal
> phishing went out from this mailbox, what data was accessed, any BEC in flight. And the cultural
> control: **report fast, zero blame** — the delta between a scare and a breach is minutes, and fear of
> looking foolish is the attacker's best friend. **[CUSTOMIZE: your exact revoke/reset runbook + IR
> contact.]**

---

## Slide 23 — Users as sensors: reporting that scales

- One-click **Report Phishing** button → routes to SOC/abuse mailbox
- Reporting one mail lets you **purge it from every inbox** and block infra
- Report rate is a real metric — track and celebrate it
- **You will never be blamed for reporting** — even false positives

> Speaker notes: Even in a technical org, humans remain the widest sensor network — and the earliest.
> A **one-click report button** that routes to the SOC turns every employee into a detection feed; one
> report lets you pull that message from every other mailbox, block the sender/infra, and pivot on IOCs
> before the campaign matures. Treat **report rate** and **time-to-first-report** as first-class metrics
> alongside click rate. Hammer the no-blame message relentlessly — silence is what the attacker counts
> on, and in a security-literate org especially, ego is the barrier. **[CUSTOMIZE: your report button /
> abuse alias / #security-help channel.]**

---

## Slide 24 — Running your own authorized GoPhish program

- **Authorization first:** leadership + HR + privacy sign-off, defined scope
- Training outcome, **never** discipline; friendly landing page for clickers
- 90-day roadmap: baseline → educate → reinforce → measure (see setup guide)
- Metrics: click ↓, **report ↑**, time-to-report ↓

> Speaker notes: We can turn all of this on ourselves — ethically. Per `gophish-setup-guide.md` Part B,
> a real internal simulation requires **written authorization** (leadership, HR, privacy), a defined
> scope and population, and a firm rule that results drive **training, never discipline** — anyone who
> clicks lands on a friendly "this was a safe test, here's the tell" page, not a scolding. Follow the
> 90-day roadmap: gentle baseline (aggregate only, no names), educate (this deck + targeted follow-up),
> reinforce with a harder round, then measure against baseline and set a cadence. Celebrate the
> **report rate**, not just a falling click rate — reporting is the behavior that compounds. **[CUSTOMIZE:
> your program owner + timeline.]**

---

## Slide 25 — Key takeaways

- Phishing targets **identity**; the perimeter is the login
- **Legacy MFA ≠ safe** — AiTM relays the session token
- **Phishing-resistant auth + DMARC enforce** are the categorical wins
- **AiTM IR = revoke sessions first**, then reset
- Break the chain at any link — depth beats any single control

> Speaker notes: The five things to leave with. If they remember only two: **phishing-resistant MFA is
> the answer to AiTM**, and **revoke sessions before resetting passwords** in AiTM response. Everything
> else — DMARC, CT-log monitoring, detonation, conditional access, out-of-band payment verification,
> user reporting — is the depth that catches the rest and buys detection time. Reframe the takeaway from
> "stop clever attackers" to "engineer identity that doesn't fall to industrialized, MFA-defeating
> campaigns."

---

## Slide 26 — Questions + resources

- **Questions?** Now, or anytime: [CUSTOMIZE: contact / channel]
- Repo: `gophish-setup-guide.md`, `ai-lure-demo-script.md`, `docker-compose.yml`
- **MITRE ATT&CK:** T1566, T1111, T1557, T1098, T1114
- Next: authorized baseline sim + phishing-resistant MFA rollout

> Speaker notes: Open the floor — this crowd will push on AiTM specifics, phishlet mechanics, and
> conditional-access edge cases; lean in. Point people to the repo for the hands-on local stack and the
> demo scripts, and to the ATT&CK techniques for mapping into your own detection content. Close on the
> two concrete next steps: stand up an authorized baseline simulation, and prioritize the
> phishing-resistant MFA rollout for high-value roles. Thank them — their scrutiny today is a real
> security control.

---

### Appendix / presenter resources
- **`gophish-setup-guide.md`** — one-command local GoPhish + Mailpit stack (Docker), the recordable
  demo flow (Part A), and the authorized internal-program guide (Part B) + 90-day roadmap.
- **`ai-lure-demo-script.md`** — the AI lure prompt, sanitized output, and the "grammar is dead" talking points.
- **`docker-compose.yml`** — the actual local stack: GoPhish admin `:3333`, phish server `:8080`,
  Mailpit `:8025`/`:1025`, all bound to `127.0.0.1`.
- **AiTM note:** the AiTM stage (Slide 13) is presented **architecturally, via diagram only** — the
  recordable demo (Slide 15) is GoPhish credential-harvesting. Do **not** stand up a live AiTM proxy
  for this talk.
- **Cross-reference note:** this deck was retargeted from the original all-staff awareness version and
  **renumbered**. `gophish-setup-guide.md` and `ai-lure-demo-script.md` still cite the *old* slide
  numbers (e.g. Slide 14/16/24/36); the demo and AI-lure **stages** map to Slides 15 and 10 here.
- **Before presenting:** replace every **[CUSTOMIZE]**, add every **[VISUAL]**, and verify the Slide 3
  statistic against a current, citable source.

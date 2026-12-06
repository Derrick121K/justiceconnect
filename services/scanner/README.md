Run the worker on an existing private JMSE machine with Python 3.11+, ClamAV and freshclam. It polls over outbound HTTPS. No public scanner port or third-party file submission is required. Configure freshclam to update the official signatures. Use the OS service manager to restart the worker on failure and monitor signature updates, quarantine age and disk usage.

Create a dedicated confirmed Supabase Auth scanner account with no practitioner, firm, client matter or administration privileges. Insert its ID into private.document_scanners as a database administrator. Set SUPABASE_URL, SUPABASE_ANON_KEY, SCANNER_EMAIL and SCANNER_PASSWORD in the host secret store. Run python3 services/scanner/worker.py. Do not give the worker a service-role key.

Validate in an isolated environment with fictional files. Check a permitted PDF, an invalid file, the EICAR antivirus test fixture, a scanner outage, stale signatures and cross-firm downloads. After acceptance, enable the database intake switch and set JCSTUDIO_VAULT_UPLOADS=true on the matching web deployment. Closing intake prevents new registrations. Existing pending files can still be scanned.

For Docker on an existing JMSE host, put the four worker variables in a local services/scanner/.env, restrict that file to the operator, and run `docker compose up --build -d` in this directory. The build context excludes secrets. The signatures service updates the shared database. The scanner mounts signatures read-only. Both containers use outbound connections and expose no ports. Keep Docker, the scanner image and ClamAV current. The host must have enough memory to load the signatures and enough free disk for updates.

With the scanner-health candidate installed, the database requires a passing self-test reported within 15 minutes as well as the manual intake switch. The worker checks benign bytes and the harmless EICAR detection fixture every five minutes and reports failure on an interrupted scan pass. The platform administration page shows only aggregate queue metrics. Keep intake closed until real scanner and restore acceptance are documented. Do not fake heartbeats; the health report is a trusted scanner assertion, not a cryptographic attestation.

## Credential-free host acceptance

Before creating any live scanner account, build the image and run the local engine test with a dedicated signature volume. From the scanner directory on the authorised JMSE Docker host:

```powershell
docker build -t jcstudio-scanner-check .
docker volume create jcstudio-scanner-preflight
docker run --rm -v jcstudio-scanner-preflight:/var/lib/clamav --entrypoint freshclam jcstudio-scanner-check --stdout
docker run --rm --network none --read-only --tmpfs /tmp:size=128m -v jcstudio-scanner-preflight:/var/lib/clamav:ro jcstudio-scanner-check python3 -B /opt/jcstudio/worker.py --self-test
```

Stop on any nonzero exit. Do not manually download definitions or bypass a 403/429 restriction. Follow https://docs.clamav.net/faq/faq-freshclam.html and retry only after the official cooldown expires. The preflight does not register a live account, transmit files, assert a database heartbeat, or open intake. After the real host preflight passes, deploy reviewed schema changes, securely provision a dedicated account, and verify the authenticated queue, quarantine and cross-firm access with fictional files in an isolated environment. A passing engine preflight alone is insufficient for production readiness.

### Windows one-command preflight

From an authorised, current checkout, run `powershell -NoProfile -File .\services\scanner\preflight-windows.ps1` in the repository root. The launcher removes prior success evidence before checking, builds the image, updates the official signatures and runs an isolated offline engine self-test. It writes only non-secret evidence to `%LOCALAPPDATA%\JMSE\JCStudio-Scanner\preflight.json` after successful execution. Share the JSON only, not credentials. A previous run or a mock test cannot satisfy this gate. This does not install or register a continuously running scanner.

## Hosted scanner identity and existing signature volume

Use the Supabase Authentication Users dashboard to create a new dedicated confirmed account with a unique random password stored in your local password manager. Do not use a personal account, share the password in chat, or paste the service-role key into the worker. Before starting Compose, a database administrator must verify the dedicated identity, remove only its automatically assigned client role, confirm no other application roles or matter/firm memberships, and enroll its ID in private.document_scanners. Keep the manual intake switch closed. The Compose configuration reuses the verified external `jcstudio-scanner-preflight` signature volume instead of creating an empty one. Keep that volume; do not delete its cooldown metadata. A successful heartbeat does not alone prove the authenticated document queue.

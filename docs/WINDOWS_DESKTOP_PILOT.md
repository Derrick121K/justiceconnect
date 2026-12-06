# Windows desktop pilot acceptance

This is a read-only pilot, not a production release. Use a separate test environment and fictional firms and records. Do not apply the pilot migrations to a live database or run live checkout.

1. Build the unsigned Windows x64 development installer through the repository workflow. Use a controlled test device; unsigned builds are not for distribution to customers. The production installer must be signed and independently verified.
2. In an isolated JusticeConnect database, apply the ordered migrations and seed two fictional verified firms with distinct members, matters and diary events. Seed only Matter Management and Court Diary for the first firm, and a different feature for the second. Fixtures are in `tests/database/desktop-roles.sql` for the disposable database runner.
3. From Platform Administration, use an active super admin with MFA to unlock the first firm. In the installed app, sign in as that firm and verify that only its licensed pilot modules and records appear. Test an unsupported module and a different firm's route; neither should return data.
4. Revoke access while a module is open. Confirm it locks on the next access check and reopening is denied. Independently confirm normal browser access still follows its existing role rules.
5. Record installer version, test commit, Windows version and pass/fail evidence. Do not distribute or charge until the signed-in tests, deployment safeguards and separate payment acceptance pass.

# Developer integration and release checks

Baseline origin [aq19930/Mizan](https://github.com/aq19930/Mizan). Local candidate branch phase1/foundation. Compare against recovery commit 8fa803e for Phase 1 only. The original local snapshot is preserved separately. Do not run the legacy source generators.

## Verification from the solution root

Use .NET 10 SDK or a compatible installed SDK with .NET 10 runtime. Flutter baseline 3.47.5 and Dart 3.13.4. Android debug previously verified with JDK 21. Use a macOS runner for iOS.

~~~powershell
dotnet restore Mizan.slnx
dotnet build Mizan.slnx -c Release --no-restore
dotnet test Mizan.slnx -c Release --no-build --no-restore
Set-Location mobile
flutter pub get --enforce-lockfile
dart analyze lib test
flutter test --no-pub
~~~

The integration test starts a local API process in Testing, selects EF InMemory and uses synthetic data. It does not verify SQL Server constraints, external services, release signing or device reception. The GitHub workflow has read-only repository permissions and no deployment step.

## Runtime configuration

| Setting | Purpose |
|---|---|
| ConnectionStrings__DefaultConnection | Required relational connection outside Testing. Use a provisioned isolated development database. |
| Jwt__Key | Random private production signing key of at least 32 bytes. Missing development key may be generated per process. |
| PORT | API port, default 8080. The Flutter emulator development URL may require an explicit override. |
| Jobs__InternalSecret | Internal jobs only. Missing credential disables the endpoints. |
| AI__Provider | Local for offline testing. Gemini is transitional. Current OpenAI adapter reads AI__OpenAIApiKey. |
| AI__ApiKey and AI__Model | Transitional Gemini configuration. Never set in Flutter. |
| Smtp__Host, Smtp__From, Smtp__Port, Smtp__User, Smtp__Password | Password recovery via STARTTLS. Use a controlled test sink. |

Set secrets with an environment-specific secret store. appsettings.Development.json is an inherited tracked template. Do not put credentials there. After provisioning an isolated schema run dotnet run --project src/Mizan.Api --no-launch-profile. Confirm /health and /health/ready separately. Never enable migration flags during ordinary launch. See [migration strategy](DATABASE_SCHEMA.md).

The mobile default points to a hosted endpoint. Override API_BASE_URL with an approved test origin ending in /api before interactive testing. Use the shared Dio provider for protected endpoints. Confirm that no real bank details, emails, device tokens or SMS enter test systems.

## Handoff

Attach task ID, commit, environment, test totals, unresolved warnings, compatibility impact and rollback plan. For release use the prior verified artifact and matching schema if rollback is needed. No deployment or live migration is authorized by a passing build. Prior deployment guides are historical where they conflict with the Phase 1 schema policy.

## Stabilization runtime

Configure Cors__Origins__0 and subsequent entries for allowed browser origins, plus Proxy__TrustedAddress for a trusted upstream IP when needed. Validate forwarding and partitioning in the target environment before rollout. Apply the reviewed Stabilization schema first. Keep signing configuration stable across restarts. Expect existing users to sign in again.

For hosted ingress set Proxy__Required=true and supply the approved immediate peer IPs through Proxy__TrustedAddresses__0, Proxy__TrustedAddresses__1 and subsequent entries. The legacy single address is also supported. The Render template requires operator input and startup fails if no peer is supplied. Verify that the ingress overwrites client forwarding headers and matches the configured peer before any rollout. Only one hop is processed. Direct mode without peers ignores forwarded headers, so an undeclared proxy would share one sign-in limit. Do not trust arbitrary headers to avoid that limit.

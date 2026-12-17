# frantic.link

Android SIP softphone for [Frantic, LLC](https://frantic.link). This tree is [linphone-android](https://gitlab.linphone.org/BC/public/linphone-android) **6.2.12** (commit `1787d217e3941d7ba5af5fe29693785a5d6ef477`) with Frantic branding, a server lock, and provisioning that only creates accounts on `sip.frantic.link`.

The user-visible name is **frantic.link**. The Play application id is **`link.frantic.softphone`**.

## License

The application is **GPLv3** (see `LICENSE.txt`). Belledonne Communications copyright headers stay in the files that came from linphone-android. The About screen keeps the Belledonne copyright line.

The binary links **linphone-sdk**, which is **AGPLv3**. A build you give to anyone outside Frantic must offer the corresponding source of **both** this app and the exact SDK version it was built against. The SDK is pinned to the Maven AAR `org.linphone:linphone-sdk-android:5.5.49` from `https://download.linphone.org/maven_repository` (it is not built in this tree). `5.5.+` was not left open because that range also matches `-pre` builds. Help → Source code opens `source_url` from `app/src/main/assets/frantic.properties`. That value is still the placeholder `https://example.com/frantic-link-softphone`. Replace it with the public source URL before a Play or customer build.

iOS is out of scope. Shipping a GPLv3/AGPLv3 app on the Apple App Store has a real license conflict; this project does not try to solve it.

## What this fork changes

- Launcher, adaptive icon, notification icon, splash, login, drawer, and About use the frantic.link mark and wordmark. Primary controls use a darkened brand green (`#0E7A34`) so white label text stays readable. The site header green is `#47704C`. The leaf itself is `#00FF5F`.
- Linphone account creation, the Linphone account assistant, telemetry, Crashlytics, log upload, version check, and Belledonne file-transfer URLs are removed or cleared.
- The app registers only to servers whose **every** resolved IPv4 address is inside the subnets in `frantic.properties`. IPv6 literals and any AAAA answer are refused. TLS certificate and hostname checks stay on.
- A user is provisioned with a username, a password, and an optional display name. The SIP domain is not taken from the link.
- Push stays RFC 8599 (`pn-provider`, `pn-param`, `pn-prid` on the REGISTER Contact) and uses Frantic's own Firebase project. Without `app/google-services.json` the build still succeeds and push is off.

## Build

Requirements: JDK 21, Android SDK platform 37 (package `platforms;android-37.2` is fine; symlink it to `platforms/android-37` if the build cannot see API 37), build-tools 37, and network access to `download.linphone.org` and Google Maven.

```bash
export ANDROID_HOME="$HOME/android-sdk"
printf 'sdk.dir=%s\n' "$ANDROID_HOME" > local.properties   # gitignored
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease
./gradlew :app:bundleRelease
```

`local.properties` is gitignored. Do not commit `sdk.dir`.

An FCM-capable build expects `app/google-services.json` in that exact path. The file is gitignored. CI and a checkout without it still build, with push left off. See [Push](#push-fcm--flexisip).

Outputs:

| Build | Path |
| --- | --- |
| Debug APK | `app/build/outputs/apk/debug/frantic-link-debug-<git>.apk` |
| Release APK | `app/build/outputs/apk/release/frantic-link-release-<git>.apk` |
| Play AAB | `app/build/outputs/bundle/release/app-release.aab` |

`versionName` is `6.2.12-frantic.1`. `versionCode` is `6020121`. Raise `versionCode` before every Play upload.

ABIs are `armeabi-v7a` and `arm64-v8a`, matching upstream. `minSdk` is 28. `targetSdk` and `compileSdk` are 37.

### Release signing and Play

Play Console for this app is approved. Upload a **signed** AAB (`bundleRelease`). Signing is read from the environment, then from a gitignored `keystore.properties` (see `keystore.properties.example`):

| Environment | `keystore.properties` |
| --- | --- |
| `FRANTIC_KEYSTORE_FILE` | `storeFile` (absolute, or relative to the repo root) |
| `FRANTIC_KEYSTORE_PASSWORD` | `storePassword` |
| `FRANTIC_KEY_ALIAS` | `keyAlias` (upload key alias `frantic-upload`) |
| `FRANTIC_KEY_PASSWORD` | `keyPassword` |

If any of the four is missing, or the keystore file is not on disk, `assembleRelease` and `bundleRelease` still run and the artifact is **unsigned**. `assembleDebug` does not use this keystore. Play will reject an unsigned AAB. Do not commit the keystore, `keystore.properties`, or `app/google-services.json`.

Play application id: `link.frantic.softphone`. The Kotlin namespace stays `org.linphone` so the prebuilt SDK and the existing code keep compiling. Do not move those packages.

## Branding

Source art lives in `branding/`:

- `frantic-logo-icon-full.png` — 512×512 site favicon. Launcher, adaptive icon, splash mark, drawer, and the **white** status-bar notification icon are derived from it.
- `logo-bright-frantic.png` — wide wordmark from the site header. Splash branding, login, and About.
- `frantic-small2.png` — smaller wordmark, kept as an alternate. Screens use the wide wordmark.

The wordmark has white letters. It is drawn on `#47704C` (`@color/frantic_header`). Do not set `android:tint` on it.

The status-bar icon is a white alpha silhouette (`drawable-nodpi/linphone_notification.png`). Android ignores color in a small notification icon. Do not replace that file with the full-color favicon.

After replacing the PNGs:

```bash
python3 branding/sync_brand_assets.py
```

Tokens in `app/src/main/res/values/colors.xml`:

| Name | Value | Use |
| --- | --- | --- |
| `frantic_green` | `#00FF5F` | Leaf, sampled from the icon |
| `frantic_green_wordmark` | `#00FF40` | Leaf in the wordmark |
| `frantic_header` | `#47704C` | Site header, splash and wordmark banners, adaptive-icon background |
| `orange_main_500` | `#0E7A34` | Primary buttons (same hue, dark enough for white text) |
| `orange_main_100` | `#E5FFEF` | Tinted surfaces |

The style names `Theme.Linphone*` are internal. The visible name comes from `<!ENTITY appName "frantic.link">` in each `values*/strings.xml`.

## Server lock

`app/src/main/assets/frantic.properties` is the only place the domain and the subnets are configured:

```
domain=sip.frantic.link
transport=tls
outbound_proxy=push.frantic.link
outbound_proxy_port=5061
allowed_cidrs=208.89.96.0/24,208.89.97.0/24,208.89.99.0/24,108.175.126.0/24
```

`transport` must be `tls`. `outbound_proxy_port` must be `5061`. The parser refuses anything else.

Accounts are `sip:user@sip.frantic.link`. REGISTER and every other request go through the outbound proxy `sip:push.frantic.link:5061;transport=tls` (Flexisip 2.6.3 at 208.89.96.112, Let's Encrypt certificate for `push.frantic.link`).

At startup and before registration the app resolves `push.frantic.link` and continues only when **every** resolved address is inside one of those CIDRs. A raw IPv4 is checked directly and a resolver result is ignored. An empty answer, a leading-zero octet, an IPv6 literal, or any IPv6 address in the set is a refusal. `push.frantic.link` must publish **only A records** in those subnets. An AAAA record makes registration fail closed. 208.89.96.112 is inside `208.89.96.0/24`.

The outbound proxy and route are forced to that URI. Domain, transport, and account-creation UI are hidden. Remote provisioning URLs are cleared and ignored, so a config file cannot point the phone at another SIP server.

There is no linphone-sdk callback that runs before the first REGISTER packet. The app disables registration until the check passes, and it checks again on network-up, account add, and `RegistrationState.Progress`. One REGISTER can still leave if DNS changes after the check and before that packet. The lock is a client check. A modified or rooted app can bypass it. Passwords and server-side rate limits still matter.

Unit tests: `app/src/test/java/org/linphone/frantic/SubnetLockTest.kt`.

## Provisioning

A link carries username, password, and an optional display name. Password values are percent-encoded. `http` is rejected. `server`, `domain`, and `proxy` are rejected unless they normalize to `sip.frantic.link`. The link cannot select the outbound proxy.

```
frantic://provision?username=USER&password=PASS&display_name=NAME
https://frantic.link/provision?username=USER&password=PASS
https://frantic.link/p?u=USER&p=PASS&n=NAME
```

Aliases: `u`/`user`, `p`/`pass`, `n`/`name`/`displayname`. The login screen also accepts a typed username and password, and it can scan a QR code of the same URI. The account identity is `sip:USER@sip.frantic.link`. The password is not written into logs by `ProvisioningCredentials.toString()`.

Android App Links for `https://frantic.link/provision` and `https://frantic.link/p` are declared. Digital Asset Links on the website are still required before Android will open those URLs without a chooser.

## Push (FCM + Flexisip)

Frantic hosts the push gateway. The app keeps Linphone's RFC 8599 Contact parameters.

Firebase is set up. Project id `frantic-link-softphone`, Android package `link.frantic.softphone`, FCM **HTTP v1** (not the legacy server key). The client file belongs at `app/google-services.json`. That path is in `.gitignore`. The build expects the file there for an FCM-capable APK or AAB. `app/google-services.json.example` shows the shape with placeholder keys. Do not commit the real file, and do not use Belledonne's file.

The Google Services plugin is applied only when `app/google-services.json` exists. A clone or CI job without it still compiles, `FirebaseInitProvider` is removed so startup does not look for `google_app_id`, and push stays off. `pn-provider` is `fcm` (from `frantic.properties`). `pn-param` and `pn-prid` come from the SDK and from that Firebase project.

Flexisip 2.6.3 is the push gateway, in front of Asterisk, at **push.frantic.link** (`208.89.96.112`), TLS on port **5061**, with a Let's Encrypt certificate for that name. The address is inside `208.89.96.0/24`. The app's outbound proxy is `sip:push.frantic.link:5061;transport=tls`. SIP identities stay on `sip.frantic.link`. `push.frantic.link` needs an **A record only** (no AAAA).

Gateway outline, from the Flexisip push-gateway HOWTO:

- Global transports and aliases for the name phones register through.
- Registrar: `reg-on-response=true`.
- Router: `fork-late=true`.
- Modules: PushNotification, ContactRouteInserter (`insert-domain=true`).
- FCM HTTP v1: a Firebase **service-account** JSON on the server (`firebase-service-accounts`). That file is not `google-services.json`, and the legacy FCM server key is not used.
- Asterisk PJSIP: keep Contact URI parameters. Start from `support_path`, `rewrite_contact`, and `direct_media` and confirm them on Frantic's Asterisk version (some versions need `support_path=no` and `rewrite_contact=no`).

Incoming-call test: app killed, screen locked, on Wi-Fi and on LTE.

Crashlytics is not applied. The messaging dependency stays so the SDK's `FirebaseMessaging` service still links.

Flexisip is AGPLv3. Running it unmodified does not by itself require a source offer. A modified Flexisip that outside users talk to does.

## Test checklist

- [ ] `./gradlew :app:testDebugUnitTest` passes (subnet check, provisioning parser, shipped `frantic.properties`).
- [ ] Debug APK installs. The launcher is the green leaf on `#47704C`. Splash and login show the wordmark on that green.
- [ ] Register over TLS to `push.frantic.link:5061` (Flexisip in front of Asterisk or FreePBX PJSIP). The certificate must validate and every A record must sit in the four CIDRs. The account identity is `sip:user@sip.frantic.link`.
- [ ] Inbound call, outbound call, DTMF, hold.
- [ ] A domain or raw IP outside the four CIDRs is rejected and does not stay registered.
- [ ] A provisioning QR with only username, password, and display name creates `sip:user@sip.frantic.link` and does not accept another server.
- [ ] With `google-services.json` present, a killed app still rings via FCM. Without the file, the app still builds and places calls while it is running.

## What Frantic still supplies

- Public git URL of this tree plus the matching linphone-sdk source, written into `source_url`.
- `push.frantic.link` published as an A record only (no AAAA) to 208.89.96.112, which is the address already named for the gateway. The Let's Encrypt certificate is in place.
- Asterisk/FreePBX contact settings as above, and `sip.frantic.link` as the identity domain the registrar accepts.
- Firebase service-account JSON on that gateway for FCM HTTP v1. The Android client file stays on the build machine at `app/google-services.json` and is not committed.
- Upload keystore. Signing reads `FRANTIC_KEYSTORE_FILE`, `FRANTIC_KEYSTORE_PASSWORD`, `FRANTIC_KEY_ALIAS` (`frantic-upload`), and `FRANTIC_KEY_PASSWORD`. Play listing graphics if they are not the in-tree mark.
- Optional support address if the debug-log mail button should go somewhere. It is blank today.

## Open issues

- No device pass yet for registration, calls, DTMF, or hold. `push.frantic.link` has to resolve to addresses inside the four CIDRs before registration succeeds.
- Release AAB is unsigned until `FRANTIC_KEYSTORE_FILE`, `FRANTIC_KEYSTORE_PASSWORD`, `FRANTIC_KEY_ALIAS`, and `FRANTIC_KEY_PASSWORD` are set. Debug APKs stay debug-signed either way. Do not commit the keystore.
- FCM is on only for a build that has `app/google-services.json` on disk. That file is gitignored, so CI and a fresh clone build with push disabled.
- The client lock is bypassable on a modified app. One REGISTER can be in flight if DNS changes after the check.
- An AAAA record for `push.frantic.link` fails the lock on purpose.
- Help → Source code still opens the example.com placeholder.
- Theme style names and some internal resource ids still say Linphone. The visible product name is frantic.link.

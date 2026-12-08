# Cloud Share+Link Developer Notes

## Scope

MiMiNavigator supports API-backed publishing for Google Drive and Dropbox. Both providers produce a provider-owned shared URL and pass it to the common `CloudLinkShortener`. Cloudflare R2 uploads image, video, and audio files to a public bucket and copies a direct URL without TinyURL.

## Cloudflare R2 media links

The file context menu offers Cloudflare R2 for image, video, and audio files regardless of mounted cloud drives. A selected file is uploaded under `miminavi/<random UUID>/<original filename>` so an existing object is never overwritten. Its direct public URL is copied only after R2 accepts the upload. Direct URLs remain public while the bucket and object remain public; revocation requires deleting the object or disabling public access. A cancelled or failed upload may leave an incomplete object in R2.

Settings → Cloud Share+Link has independent enable switches for Google Drive, Dropbox, and Cloudflare R2. Google Drive and Dropbox remain enabled by default for existing users; Cloudflare R2 starts disabled until explicitly enabled. A disabled provider's entire settings card is dimmed and its credential controls are unavailable; its enable switch remains usable. The provider remains visible but disabled in the file or directory Share+Link menu. The menu keeps Cloud settings accessible. Disabling a provider does not delete its saved credentials or previously published files.

Create an R2 bucket in the Cloudflare dashboard, enable a custom domain for production traffic (or the rate-limited `r2.dev` development URL), and create a bucket-scoped R2 API token with **Object Read & Write** access. R2 provides an **Access Key ID** and **Secret Access Key** for its S3 API; a general Cloudflare API token cannot be used as the S3 secret. Save the Account ID, bucket name, public URL, and both S3 keys in Settings → Cloud Share+Link. The secret is only shown by Cloudflare when created. Credentials are stored in `~/.mimi/cloud_link_credentials.json` with mode 0600. The upload uses AWS Signature Version 4 and streams the local file through URLSession.

The feature is intentionally narrow. MiMiNavigator remains a filesystem-first application and does not treat provider APIs as general remote filesystems.

## Service Flow

### Google Drive

1. Authenticate with the configured Google Desktop OAuth client.
2. Ensure the remote `Public` folder exists.
3. Upload the selected file or directory.
4. Apply view-only public permission.
5. Resolve the provider share URL.
6. Shorten and copy the branded URL.

### Dropbox

1. Authenticate with OAuth PKCE.
2. Resolve or create the mounted `Public` folder.
3. Copy the selected item to a collision-safe local destination.
4. Wait for Dropbox to synchronize and index the remote path.
5. Resolve or create a view-only shared URL.
6. Shorten and copy the branded URL.

## Shortener

`CloudLinkShortener` is shared by both providers and uses TinyURL when the user has configured an API token:

```text
https://api.tinyurl.com/create
```

It generates aliases in this format:

```text
mimiNavi<word shorter than 6 letters><word shorter than 6 letters><word shorter than 4 letters>
```

Example:

```text
https://tinyurl.com/mimiNaviMapleRiverFox
```

The bundled words were sourced from the online EFF Short Wordlist #1 and filtered to lowercase ASCII words with at most five letters. The third word is additionally filtered to at most three letters. Each word is chosen locally and independently with `SystemRandomNumberGenerator`, title-cased, and concatenated without separators. This keeps aliases readable while allowing only Latin letters and avoiding network dependency or URL escaping.

## Failure Handling

The shortener retries these failures with a fresh alias:

- Alias conflict responses.
- HTTP 429 rate limiting.
- HTTP 5xx temporary service failures.

Other service rejections fail immediately and are reported through the Share+Link progress panel.

## Credential Storage

Runtime Share+Link credentials are read from the local config before Keychain to avoid repeated macOS Keychain prompts:

```text
~/.mimi/cloud_link_credentials.json
```

The file is written with `0600` permissions and can contain:

- `googleDriveRefreshToken`
- `dropboxRefreshToken`
- `tinyURLAPIToken`

Google Drive reads its OAuth client secret from the environment variable `MIMI_GOOGLE_DRIVE_CLIENT_SECRET` or from the local configuration entered in Settings. A fresh installation starts without OAuth credentials:

```text
~/.mimi/google_drive_oauth.json
```

Google Drive refresh tokens are stored in `~/.mimi/cloud_link_credentials.json` first. `GoogleDriveTokenStore` can still mirror to and migrate from Keychain service `Senatov.MiMiNavigator.GoogleDrive`, account `refresh-token`.

Dropbox uses PKCE without an embedded app secret. Its refresh token is stored in `~/.mimi/cloud_link_credentials.json` first. `DropboxTokenStore` can still mirror to and migrate from Keychain service `Senatov.MiMiNavigator.Dropbox`, account `refresh-token`.

TinyURL uses `tinyURLAPIToken` from `~/.mimi/cloud_link_credentials.json` first, then the Keychain mirror. Without a token, Share+Link copies the original provider URL. The Keychain mirror service is `Senatov.MiMiNavigator.TinyURL`, account `api-token`.

Settings → Cloud Share+Link lets users edit Google client secret, Google refresh token, Dropbox refresh token, and TinyURL API token. Provider actions are disabled while required credentials are missing; a separate setup action shows guidance once and opens the relevant Settings pane. TinyURL guidance is also shown once, but leaving TinyURL empty continues with the original long link.

Never log access tokens, refresh tokens, authorization codes, PKCE verifiers, or OAuth client secrets.

## Regression Coverage

`MiMiNavigatorTests.testCloudLinkAliasesUseThreeShortLatinWords` generates 1,000 samples and verifies:

- Every alias starts with `mimiNavi`.
- The first two words contain one to five lowercase Latin letters.
- The third word contains one to three lowercase Latin letters.
- The resulting alias contains letters only.

Provider integration still requires manual validation with mounted desktop clients and valid OAuth accounts. Unit tests must not create real public short links because doing so leaves external service state behind.

# Secrets

The release pipeline's secrets live in Bitwarden Secrets Manager (the project shared with the other repos), under
the prefix `ELAPSE_`. `bun secrets` is the only way to touch them; no command here ever prints a value.

| Secret                       | What                                                                                              |
| ---------------------------- | ------------------------------------------------------------------------------------------------- |
| `APPLE_CERTIFICATE`          | The Developer ID Application certificate, a base64 `.p12`                                         |
| `APPLE_CERTIFICATE_PASSWORD` | The `.p12`'s export password                                                                      |
| `APPLE_SIGNING_IDENTITY`     | `Developer ID Application: Name (TEAMID)`                                                         |
| `APPLE_ID`                   | The Apple Account's email, for notarization                                                       |
| `APPLE_PASSWORD`             | An app-specific password of `APPLE_ID`                                                            |
| `APPLE_TEAM_ID`              | The Apple Developer team ID                                                                       |
| `SPARKLE_PRIVATE_KEY`        | The EdDSA key that signs the Sparkle appcast; its public half is `SUPublicEDKey` in `Info.plist`  |
| `HOMEBREW_TAP_DEPLOY_KEY`    | A private SSH deploy key with write access to `kedrzu/homebrew-tap` only, for pushing the cask    |

`SPARKLE_PRIVATE_KEY` was created with `generate_keys --account elapse`, exported with `generate_keys -x` and set
through stdin. The public half of `HOMEBREW_TAP_DEPLOY_KEY` is registered on `kedrzu/homebrew-tap` as a deploy key
with write access.

## Commands

Run from the repo root after `bun install`.

```bash
bun secrets login                 # sign in to Bitwarden (asks for the access token)
bun secrets set APPLE_ID          # hidden prompt; or `< file`, or --prompt for a desktop dialog
bun secrets list                  # keys in the store, never values
bun secrets refresh               # re-read the store, dropping the 8 h cache
bun secrets push-github           # set every secret in the repo's GitHub Actions secrets
bun secrets push-github --repo owner/name
bun secrets run -- <command>      # a command with the secrets in its environment
```

`push-github` defaults to `kedrzu/elapse` and needs `gh` logged in with access to the repository's secrets. It
reads the store, refuses to start when any secret is missing (naming them), then runs `gh secret set <NAME>` per
secret with the value on stdin, printing `set <NAME>` only.

CI reads the GitHub secrets only; it never reaches Bitwarden.

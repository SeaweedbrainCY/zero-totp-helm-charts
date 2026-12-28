# zero-totp-helm-charts
Helm Charts of Zero-TOTP


## Choose your database

| `database.type` | What you get | Example |
|---|---|---|
| `embedded` (default) | The chart runs a database server for you (MariaDB today, `database.embedded.engine`) | [`examples/mariadb.yaml`](examples/mariadb.yaml) |
| `external` | You provide a MariaDB server, with a user and an empty database (`database.external.host`) | [`examples/external.yaml`](examples/external.yaml) |

You also need an ingress controller and a TLS certificate (e.g. with cert-manager). The ingress
controller must overwrite `X-Forwarded-For` with the real client IP.

## Installation

### 1 - Create the Secret

```bash
kubectl create namespace zero-totp

# Work in a private temporary directory
cd "$(mktemp -d)"
openssl genrsa -out private.pem 4096
openssl rsa -in private.pem -pubout -out public.pem
openssl rand -hex 64 | tr -d '\n' > flask-secret-key
openssl rand -hex 64 | tr -d '\n' > server-side-encryption-key
openssl rand -hex 32 | tr -d '\n' > database-password
openssl rand -hex 32 | tr -d '\n' > database-root-password

kubectl -n zero-totp create secret generic zero-totp-secrets --from-file=.
```

With an external database, write your own password in `database-password` instead (alphanumeric
only, without a trailing newline). `database-root-password` is not needed.

Optional keys, only needed when the matching feature is enabled in `api.config`. Create them in the
same private directory and add them to the Secret afterwards (existing keys are kept, the API pods
restart and pick them up):

```bash
openssl rand -hex 32 | tr -d '\n' > smtp-password                  # features.emails (validation)
openssl rand -hex 32 | tr -d '\n' > node-name-hmac-secret          # api.health_check
openssl rand -hex 32 | tr -d '\n' > sentry-dsn                     # features.sentry

kubectl -n zero-totp create secret generic zero-totp-secrets \
  --from-file=. --dry-run=client -o yaml | kubectl apply -f -
```

> [!important]
> Back up these files somewhere safe, then delete them. Without `server-side-encryption-key`, some
> of the data in your database is unreadable.

### 2 - Install

Copy one of the examples to `my-values.yaml`, edit it, then run from this repository:

```bash
helm -n zero-totp install zero-totp oci://ghcr.io/seaweedbraincy/charts/zero-totp -f my-values.yaml
```

Then follow the printed instructions to run the initial database migration.

## Configuration

All the options are documented with their defaults in
[`charts/zero-totp/values.yaml`](charts/zero-totp/values.yaml). This section explains what they do.

### General

| Value | Default | Description |
|---|---|---|
| `domain` | `""` | **Required.** Public domain of the instance, without protocol or path. Also sets `api.config.environment.domain`. |
| `existingSecret` | `""` | **Required.** Name of the Secret you created in step 1. It holds the signing keys (mounted as files) and the passwords (injected as environment variables). |
| `nameOverride` / `fullnameOverride` | `""` | Helm name overrides, as usual. |

### `database`

| Value | Default | Description |
|---|---|---|
| `database.type` | `embedded` | `embedded`: the chart deploys a database server in your cluster. `external`: you run the server yourself. |
| `database.name` | `zero_totp` | Name of the database. |
| `database.user` | `api` | User Zero-TOTP connects with. The password always comes from the Secret key `database-password`, in both modes. |

With `database.type: embedded`:

| Value | Default | Description |
|---|---|---|
| `database.embedded.engine` | `mariadb` | Engine to run. Only `mariadb` is supported today. |
| `database.embedded.image` | `mariadb:11.8` | Image of the database server. |
| `database.embedded.storage.size` | `5Gi` | Size of the PersistentVolumeClaim holding the database files. |
| `database.embedded.storage.className` | `""` | StorageClass; empty means the cluster default. |
| `database.embedded.resources` | `{}` | CPU/memory requests and limits for the database pod. |

With `database.type: external`:

| Value | Default | Description |
|---|---|---|
| `database.external.host` | `""` | Hostname of your MariaDB server. **Required.** |
| `database.external.port` | `3306` | Port of your MariaDB server. |

The server must already contain the database `database.name` and the user `database.user`, with
the password from the Secret.

### `web` and `api` pods

| Value | Default (`web` / `api`) | Description |
|---|---|---|
| `replicaCount` | `1` | Number of pods. Keep it at `1` if you enable `autoMigrate`. |
| `image.repository` | `ghcr.io/seaweedbraincy/zero-totp-frontend` / `...zero-totp-api` | Image to use. |
| `image.tag` | `""` | Defaults to the chart's app version. Never use `latest`. The API tag must support `${ENV_VAR}` placeholders in `config.yml` (`2.3.9` does NOT). |
| `image.pullPolicy` | `IfNotPresent` | Image pull policy. |
| `uid` / `gid` | `101` / `101`, `1001` / `1001` | User and group the container runs as. |
| `resources` | `{}` | CPU/memory requests and limits. |

The API pod also has:

| Value | Default | Description |
|---|---|---|
| `api.autoMigrate` | `false` | Run the database migration when the API starts. Off by default so you can back up first; then run the migration manually (see the install output). The deployment switches to the `Recreate` strategy when enabled, so keep `replicaCount: 1`. |

### `api.config`

The whole Zero-TOTP configuration, rendered as-is into `config.yml`
(see [upstream's config example](https://github.com/Zero-TOTP/Zero-TOTP/blob/master/api/config/config-example.yml)).
The chart only overrides `environment.domain` (from the top-level `domain`) and, when
`database.database_uri` is left empty, `database.database_uri`. Changing this block restarts the
API pods automatically.

> [!important]
> NEVER write secrets here: `${VAR}` placeholders are replaced by the API at startup from
> environment variables, all sourced from `existingSecret`.

Mandatory fields are listed in the
[upstream docs](https://docs.zero-totp.com/latest/self-host/setup/api/#mandatory-configuration-fields);
the chart's defaults already cover them. The rest:

**`api` section**

| Value | Default | Description |
|---|---|---|
| `api.config.api.port` | `8080` | Port the API listens on. |
| `api.config.api.trusted_proxy` | `[]` | IPs (or CIDRs) of your ingress controller. Without it, the API can't see real client IPs and **skips login rate limiting**. |
| `api.config.api.private_key_path` / `public_key_path` | `/api/secret/*.pem` | Paths of the signing keys, mounted from the Secret. Leave as-is. |
| `api.config.api.flask_secret_key` | `"${FLASK_SECRET_KEY}"` | From the Secret key `flask-secret-key`. |
| `api.config.api.server_side_encryption_key` | `"${SERVER_SIDE_ENCRYPTION_KEY}"` | From the Secret key `server-side-encryption-key`. |
| `api.config.api.session_token_validity` | `600` | Validity of a session token, in seconds. |
| `api.config.api.refresh_token_validity` | `86400` | Validity of a refresh token, in seconds. |
| `api.config.api.session_validity` | `604800` | Maximum session lifetime, in seconds. |
| `api.config.api.health_check.node_check_enabled` | `false` | Set to `true` to enable cluster node checks; then set `node_name` and add a `node-name-hmac-secret` key to the Secret. |
| `api.config.api.health_check.node_name` | `""` | Name of this node, used by the health check. |

**`environment` section**

| Value | Default | Description |
|---|---|---|
| `api.config.environment.type` | `production` | Leave as-is. |
| `api.config.environment.domain` | `""` | Managed by the chart from the top-level `domain`. Do not set it here. |
| `api.config.environment.config_version` | `1.0` | Do not change: server-side encryption requires `>= 1.0`. |

**`database` section**

| Value | Default | Description |
|---|---|---|
| `api.config.database.database_uri` | `""` | Built by the chart from the `database.*` values when left empty. Set it to override (e.g. a unix socket); use `${DATABASE_PASSWORD}` for the password. |

**`features` section**

| Value | Default | Description |
|---|---|---|
| `api.config.features.signup_enabled` | `true` | Allow new users to sign up. |
| `api.config.features.emails.require_email_validation` | `false` | Require users to validate their email by link. When `true`, the SMTP settings below are required (the API refuses to start otherwise), and the Secret needs a `smtp-password` key. |
| `api.config.features.emails.email_sender_address` | `""` | "From" address of validation emails. |
| `api.config.features.emails.email_smtp_server` / `email_smtp_port` / `email_smtp_username` | `""` / `587` / `""` | SMTP server to send validation emails. |
| `api.config.features.emails.email_smtp_password` | `"${SMTP_PASSWORD}"` | From the Secret key `smtp-password`. |
| `api.config.features.rate_limiting.login_attempts_limit_per_ip` | `10` | Failed login attempts allowed per IP before a ban. |
| `api.config.features.rate_limiting.login_ban_time` | `15` | Login ban duration, in minutes. |
| `api.config.features.rate_limiting.send_email_attempts_limit_per_user` | `5` | Validation emails allowed per user. |
| `api.config.features.rate_limiting.email_ban_time` | `60` | Email ban duration, in minutes. |
| `api.config.features.sentry` | `{}` | Leave empty to disable Sentry. To enable, set `sentry.dsn: "${SENTRY_DSN}"` and add a `sentry-dsn` key to the Secret. |
| `api.config.features.default_backup_configuration.backup_minimum_count` | `20` | Minimum number of backups to keep per user. |
| `api.config.features.default_backup_configuration.max_age_in_days` | `30` | Maximum age of a backup, in days. |
| `api.config.features.google_drive_backup.enabled` | `false` | Back up users' TOTP seeds to their own Google Drive. |
| `api.config.features.google_drive_backup.client_secret_file_path` | `.secret/client_secret.json` | Path of the OAuth client secret file; it must be mounted with `api.extraVolumes` / `api.extraVolumeMounts` (see below). |
| `api.config.features.ip_geolocation.enabled` | `false` | Show the country of login IPs. Needs a GeoIP database (`.mmdb` file) mounted with `api.extraVolumes` / `api.extraVolumeMounts`. |
| `api.config.features.ip_geolocation.geoip_database_path` | `""` | Path of the mounted `.mmdb` file. |

### `ingress`

| Value | Default | Description |
|---|---|---|
| `ingress.enabled` | `true` | Create an Ingress for `domain`. |
| `ingress.className` | `""` | IngressClass to use (e.g. `traefik`, `nginx`). |
| `ingress.annotations` | `{}` | Annotations, e.g. `cert-manager.io/cluster-issuer: letsencrypt`. |
| `ingress.tls.enabled` | `true` | Terminate TLS at the Ingress. Zero-TOTP requires HTTPS; only disable this if TLS is terminated in front of the Ingress. |
| `ingress.tls.secretName` | `""` | Secret holding the certificate; defaults to `<fullname>-tls`. |

### Extra volumes and environment variables

`api.extraEnv`, `api.extraVolumes` and `api.extraVolumeMounts` are passed through as-is, for
features that need files mounted in the pod (Google Drive credentials, GeoIP database):

```yaml
api:
  config:
    features:
      google_drive_backup:
        enabled: true
      ip_geolocation:
        enabled: true
        geoip_database_path: /geoip/GeoLite2-City.mmdb
  extraVolumes:
    - name: geoip
      persistentVolumeClaim:
        claimName: geoip
  extraVolumeMounts:
    - name: geoip
      mountPath: /geoip
      readOnly: true
```

## See the generated Kubernetes YAML

No cluster needed:

```bash
helm template zero-totp charts/zero-totp -f examples/mariadb.yaml --output-dir rendered
```

The plain Kubernetes files are in `rendered/zero-totp/templates/`. Rendered examples of both
database setups are committed in [`rendered/mariadb/`](rendered/mariadb) and
[`rendered/external/`](rendered/external).
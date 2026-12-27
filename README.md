# zero-totp-helm-charts
Helm Charts of Zero-TOTP


## Choose your database

| `database.type` | What you get | Example |
|---|---|---|
| `mariadb` (default) | The chart runs a MariaDB server | [`examples/mariadb.yaml`](examples/mariadb.yaml) |
| `external` | You provide a MariaDB server, with a user and an empty database | [`examples/external.yaml`](examples/external.yaml) |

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

> [!important]
> Back up these files somewhere safe, then delete them. Without `server-side-encryption-key`, some
> of the data in your database is unreadable.

### 2 - Install

Copy one of the examples to `my-values.yaml`, edit it, then run from this repository:

```bash
helm -n zero-totp install zero-totp charts/zero-totp -f my-values.yaml
```

Then follow the printed instructions to run the initial database migration.

All the options are in [`values.yaml`](charts/zero-totp/values.yaml).

## See the generated Kubernetes YAML

No cluster needed:

```bash
helm template zero-totp charts/zero-totp -f examples/mariadb.yaml --output-dir rendered
```

The plain Kubernetes files are in `rendered/zero-totp/templates/`.

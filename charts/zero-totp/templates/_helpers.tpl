{{/*
Expand the name of the chart.
*/}}
{{- define "zero-totp.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "zero-totp.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "zero-totp.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "zero-totp.labels" -}}
helm.sh/chart: {{ include "zero-totp.chart" . }}
{{ include "zero-totp.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "zero-totp.selectorLabels" -}}
app.kubernetes.io/name: {{ include "zero-totp.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Per-component names. Truncated to 59 so that the suffix fits in the 63 chars limit.
*/}}
{{- define "zero-totp.api.fullname" -}}
{{- printf "%s-api" (include "zero-totp.fullname" . | trunc 59 | trimSuffix "-") }}
{{- end }}

{{- define "zero-totp.web.fullname" -}}
{{- printf "%s-web" (include "zero-totp.fullname" . | trunc 59 | trimSuffix "-") }}
{{- end }}

{{/*
Per-component selector labels. The component label is what prevents the web Service
from sending traffic to the API pods, and vice versa.
*/}}
{{- define "zero-totp.api.selectorLabels" -}}
{{ include "zero-totp.selectorLabels" . }}
app.kubernetes.io/component: api
{{- end }}

{{- define "zero-totp.web.selectorLabels" -}}
{{ include "zero-totp.selectorLabels" . }}
app.kubernetes.io/component: web
{{- end }}

{{- define "zero-totp.mariadb.fullname" -}}
{{- printf "%s-mariadb" (include "zero-totp.fullname" . | trunc 44 | trimSuffix "-") }}
{{- end }}

{{- define "zero-totp.mariadb.selectorLabels" -}}
{{ include "zero-totp.selectorLabels" . }}
app.kubernetes.io/component: mariadb
{{- end }}

{{/*
"host:port" of the database, depending on database.type and database.embedded.engine
*/}}
{{- define "zero-totp.database.address" -}}
{{- if eq .Values.database.type "embedded" -}}
{{- if ne .Values.database.embedded.engine "mariadb" -}}
{{ fail (printf "database.embedded.engine %q is not supported: use \"mariadb\" (or database.type \"external\")" .Values.database.embedded.engine) }}
{{- end -}}
{{ include "zero-totp.mariadb.fullname" . }}:3306
{{- else if eq .Values.database.type "external" -}}
{{ required "database.external.host is required when database.type is external" .Values.database.external.host }}:{{ .Values.database.external.port }}
{{- else if eq .Values.database.type "mariadb" -}}
{{ fail "database.type \"mariadb\" no longer exists: use database.type \"embedded\" (with database.embedded.engine: mariadb)" }}
{{- else -}}
{{ fail "database.type must be \"embedded\" or \"external\"" }}
{{- end -}}
{{- end }}

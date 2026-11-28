{{/*
Chart name.
*/}}
{{- define "obsidian.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Full name of all resources, truncated to 63 characters for DNS names.
*/}}
{{- define "obsidian.fullname" -}}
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

{{- define "obsidian.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "obsidian.labels" -}}
helm.sh/chart: {{ include "obsidian.chart" . }}
{{ include "obsidian.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: obsidian
{{- end }}

{{- define "obsidian.selectorLabels" -}}
app.kubernetes.io/name: {{ include "obsidian.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: router
{{- end }}

{{- define "obsidian.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "obsidian.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "obsidian.image" -}}
{{- if .Values.image.digest }}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest }}
{{- else }}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}
{{- end }}

{{/*
Secret holding the API token.
*/}}
{{- define "obsidian.tokenSecretName" -}}
{{- default (printf "%s-api-token" (include "obsidian.fullname" .)) .Values.api.auth.existingSecret }}
{{- end }}

{{/*
Secret holding the webhooks file, empty when there are no webhooks.
*/}}
{{- define "obsidian.webhooksSecretName" -}}
{{- if .Values.webhooksExistingSecret }}
{{- .Values.webhooksExistingSecret }}
{{- else if .Values.webhooks }}
{{- printf "%s-webhooks" (include "obsidian.fullname" .) }}
{{- end }}
{{- end }}

{{/*
Routes as the value of --mapping: hostname=backend, comma-separated, sorted by hostname.
*/}}
{{- define "obsidian.mapping" -}}
{{- $routes := list }}
{{- range $host, $backend := .Values.routes }}
{{- if not $backend }}
{{- fail (printf "routes: %s has no backend" $host) }}
{{- end }}
{{- $routes = append $routes (printf "%s=%s" $host $backend) }}
{{- end }}
{{- join "," $routes }}
{{- end }}

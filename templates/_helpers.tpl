{{/*
=============================================================================
Kubeflow Pipelines – Helm Template Helpers
=============================================================================
*/}}

{{/* Chart-Name */}}
{{- define "kfp.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Release-qualifizierter Vollname */}}
{{- define "kfp.fullname" -}}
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

{{/* Chart-Label */}}
{{- define "kfp.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Standard-Labels (für alle Ressourcen) */}}
{{- define "kfp.labels" -}}
helm.sh/chart: {{ include "kfp.chart" . }}
{{ include "kfp.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: kubeflow-pipelines
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/* Selector-Labels (minimal – für matchLabels) */}}
{{- define "kfp.selectorLabels" -}}
app.kubernetes.io/name: {{ include "kfp.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Image-Helper: Baut den vollständigen Image-Pfad zusammen.
Wenn global.imageRegistry gesetzt ist, wird er dem Repository vorangestellt.
Verwendung: include "kfp.image" (dict "imageConfig" .Values.images.apiServer "global" .Values.global)

Wenn global.imageRegistry = "nexus.example.com":
  kubeflow/kfp-api-server:2.16.0  →  nexus.example.com/kubeflow/kfp-api-server:2.16.0

Wenn global.imageRegistry = "":
  kubeflow/kfp-api-server:2.16.0  →  kubeflow/kfp-api-server:2.16.0 (Original-Upstream)
*/}}
{{- define "kfp.image" -}}
{{- $cfg := .imageConfig -}}
{{- $registry := .global.imageRegistry -}}
{{- if $registry -}}
{{- printf "%s/%s:%s" $registry $cfg.repository $cfg.tag -}}
{{- else -}}
{{- printf "%s:%s" $cfg.repository $cfg.tag -}}
{{- end -}}
{{- end }}

{{/* ImagePullSecrets Block */}}
{{- define "kfp.imagePullSecrets" -}}
{{- if .Values.imagePullSecrets }}
imagePullSecrets:
{{- range .Values.imagePullSecrets }}
  - name: {{ .name }}
{{- end }}
{{- end }}
{{- end }}

{{/* Standard Pod Security Context */}}
{{- define "kfp.podSecurityContext" -}}
{{- toYaml .Values.podSecurityContext }}
{{- end }}

{{/* Standard Container Security Context */}}
{{- define "kfp.containerSecurityContext" -}}
{{- toYaml .Values.containerSecurityContext }}
{{- end }}

{{/* Name des DB-Secrets */}}
{{- define "kfp.dbSecretName" -}}
{{- if .Values.postgresql.existingSecret -}}
{{- .Values.postgresql.existingSecret -}}
{{- else -}}
{{- include "kfp.fullname" . }}-postgres-secret
{{- end -}}
{{- end }}

{{/* Name des S3-Secrets */}}
{{- define "kfp.s3SecretName" -}}
{{- if .Values.objectStore.existingSecret -}}
{{- .Values.objectStore.existingSecret -}}
{{- else -}}
mlpipeline-minio-artifact
{{- end -}}
{{- end }}

{{/* Name des Cache-Webhook-TLS-Secrets */}}
{{- define "kfp.cacheWebhookTLSSecret" -}}
{{- if .Values.cache.tls.existingSecret -}}
{{- .Values.cache.tls.existingSecret -}}
{{- else -}}
webhook-server-tls
{{- end -}}
{{- end }}

{{/* NodeSelector + Tolerations + Affinity + PriorityClass Block */}}
{{- define "kfp.scheduling" -}}
{{- with .Values.nodeSelector }}
nodeSelector:
{{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.tolerations }}
tolerations:
{{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.affinity }}
affinity:
{{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.priorityClassName }}
priorityClassName: {{ . }}
{{- end }}
{{- end }}

{{/*
Extra-Umgebungsvariablen für alle Pods (z.B. HTTP_PROXY, HTTPS_PROXY, NO_PROXY).
Verwendung in Deployment-Templates:
  env:
    ... (komponentenspezifische vars)
    {{- include "kfp.extraEnv" . | nindent 12 }}
*/}}
{{- define "kfp.extraEnv" -}}
{{- range .Values.extraEnv }}
- name: {{ .name }}
  value: {{ .value | quote }}
{{- end }}
{{- end }}

{{/*
Standard Pod-Annotations – werden in alle Deployments eingefügt.
Enthält: cluster-autoscaler safe-to-evict + optionale Istio-Annotations.
Verwendung in pod.metadata.annotations:
  annotations:
    {{- include "kfp.podAnnotations" . | nindent 8 }}
*/}}
{{- define "kfp.podAnnotations" -}}
cluster-autoscaler.kubernetes.io/safe-to-evict: "true"
{{- if .Values.istio.enabled }}
{{- if .Values.istio.excludeOutboundPorts }}
traffic.sidecar.istio.io/excludeOutboundPorts: {{ .Values.istio.excludeOutboundPorts | quote }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Cache-Server-spezifische Pod-Annotations (zusätzlich zu kfp.podAnnotations).
Schließt den Webhook-Port 8443 von Istio-Inbound-Interception aus, damit der
K8s API-Server direkt mit dem Cache-Webhook kommunizieren kann.
*/}}
{{- define "kfp.cacheServerAnnotations" -}}
{{- include "kfp.podAnnotations" . }}
{{- if .Values.istio.enabled }}
traffic.sidecar.istio.io/excludeInboundPorts: "8443"
{{- end }}
{{- end }}

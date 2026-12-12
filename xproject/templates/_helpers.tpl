{{- define "xproject.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Labels of every object.
*/}}
{{- define "xproject.labels" -}}
{{- $labels := dict
  "helm.sh/chart" (include "xproject.chart" .)
  "app.kubernetes.io/name" .Values.project
  "app.kubernetes.io/instance" .Release.Name
  "app.kubernetes.io/managed-by" .Release.Service -}}
{{- toYaml (merge $labels (.Values.commonLabels | default dict)) -}}
{{- end -}}

{{/*
The AppProject's name, <project>-<name>.
*/}}
{{- define "xproject.appProject" -}}
{{- printf "%s-%s" .Values.project .Values.name -}}
{{- end -}}

{{/*
An environment's namespace, <project>-<environment>. Context: (list $ <environment name>).
*/}}
{{- define "xproject.namespace" -}}
{{- printf "%s-%s" (index . 0).Values.project (index . 1) -}}
{{- end -}}

{{/*
A value rendered with tpl: a string as it is, anything else as YAML. Context:
(dict "value" <value> "context" $). The result is YAML text.
*/}}
{{- define "xproject.render" -}}
{{- if kindIs "string" .value -}}
{{- tpl .value .context -}}
{{- else -}}
{{- tpl (toYaml .value) .context -}}
{{- end -}}
{{- end -}}

{{/*
A quantity as a string, whole numbers without an exponent (values parse numbers as floats).
*/}}
{{- define "xproject.quantity" -}}
{{- if and (kindIs "float64" .) (eq . (. | int64 | float64)) -}}
{{- . | int64 | toString -}}
{{- else -}}
{{- toString . -}}
{{- end -}}
{{- end -}}

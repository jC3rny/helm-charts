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
An environment's tier: the tier of tiers that lists its name; empty in none. Context:
(list $ <environment name>).
*/}}
{{- define "xproject.tierOf" -}}
{{- $root := index . 0 -}}
{{- $environment := index . 1 -}}
{{- range $root.Values.tiers -}}
{{- if has $environment (.environments | default list) -}}{{ .name }}{{- end -}}
{{- end -}}
{{- end -}}

{{/*
The tiers with environments, in the order of tiers, as a JSON list: one AppProject each.
*/}}
{{- define "xproject.tiers" -}}
{{- $tiers := list -}}
{{- range .Values.tiers -}}
{{- $names := .environments | default list -}}
{{- $used := false -}}
{{- range $.Values.environments -}}
{{- if has .name $names -}}{{- $used = true -}}{{- end -}}
{{- end -}}
{{- if $used -}}{{- $tiers = append $tiers .name -}}{{- end -}}
{{- end -}}
{{- toJson $tiers -}}
{{- end -}}

{{/*
A tier's AppProject name, <project>-<name>; name defaults to the tier. Context: (list $ <tier>).
*/}}
{{- define "xproject.appProject" -}}
{{- $root := index . 0 -}}
{{- $tier := index . 1 -}}
{{- $appFactory := index ($root.Values.appFactory | default dict) $tier | default dict -}}
{{- printf "%s-%s" $root.Values.project ($appFactory.name | default $tier) -}}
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

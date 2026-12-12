{{/*
Checks across values that values.schema.json cannot express. Every failure names the value.
*/}}
{{- define "xproject.validate" -}}
{{- $v := .Values -}}

{{- /* required */ -}}
{{- if not $v.project -}}
{{- fail "xproject: project is required" -}}
{{- end -}}
{{- if not $v.name -}}
{{- fail "xproject: name is required" -}}
{{- end -}}

{{- /* names: a namespace is a DNS label, so <project>-<environment> fits in 63 characters */ -}}
{{- $appProject := include "xproject.appProject" . -}}
{{- if gt (len $appProject) 63 -}}
{{- fail (printf "xproject: the AppProject name %s is longer than 63 characters; shorten project or name" $appProject) -}}
{{- end -}}
{{- $environments := list -}}
{{- range $v.environments -}}
{{- if has .name $environments -}}
{{- fail (printf "xproject: environments lists %s twice" .name) -}}
{{- end -}}
{{- $environments = append $environments .name -}}
{{- $namespace := include "xproject.namespace" (list $ .name) -}}
{{- if gt (len $namespace) 63 -}}
{{- fail (printf "xproject: the namespace %s (environment %s) is longer than 63 characters; shorten project or the environment's name" $namespace .name) -}}
{{- end -}}
{{- end -}}

{{- /* labels: the tier is a label value only through labelKeys.tier; one key per value */ -}}
{{- if and $v.labelKeys.tier (not $v.tier) -}}
{{- fail "xproject: tier is required when labelKeys.tier is set" -}}
{{- end -}}
{{- $labelKeys := list -}}
{{- range $field := list "project" "tier" "environment" -}}
{{- with index $v.labelKeys $field -}}
{{- if has . $labelKeys -}}
{{- fail (printf "xproject: labelKeys.%s repeats the key %s of another labelKeys field" $field .) -}}
{{- end -}}
{{- $labelKeys = append $labelKeys . -}}
{{- end -}}
{{- end -}}

{{- /* destinations: Argo CD refuses an AppProject that lists one twice */ -}}
{{- $seen := list -}}
{{- $destinations := list -}}
{{- range $v.environments -}}
{{- $destinations = append $destinations (dict "server" $v.argocd.destinationServer "namespace" (include "xproject.namespace" (list $ .name))) -}}
{{- end -}}
{{- range concat $destinations ($v.destinations | default list) -}}
{{- $namespace := .namespace | default "" -}}
{{- range $field, $target := pick . "server" "name" -}}
{{- $key := printf "%s %s %s" $field $target $namespace -}}
{{- if has $key $seen -}}
{{- fail (printf "xproject: the destination %s %s, namespace %s, is listed twice (the environments' namespaces are destinations already)" $field $target $namespace) -}}
{{- end -}}
{{- $seen = append $seen $key -}}
{{- end -}}
{{- end -}}

{{- /* members get a role only with actions to allow */ -}}
{{- if and $v.members (not $v.memberRole.actions) -}}
{{- fail "xproject: memberRole.actions is empty, so members would get a role that allows nothing" -}}
{{- end -}}

{{- /* repositories: unique names, no credentials in values, repo-creds bounded by a trailing / */ -}}
{{- $credentials := list "username" "password" "sshPrivateKey" "githubAppPrivateKey" "tlsClientCertKey" "bearerToken" "gcpServiceAccountKey" -}}
{{- $repositories := list -}}
{{- range $v.repositories -}}
{{- $repository := .name -}}
{{- if has $repository $repositories -}}
{{- fail (printf "xproject: repositories lists %s twice" $repository) -}}
{{- end -}}
{{- $repositories = append $repositories $repository -}}
{{- if and (eq .secretType "repo-creds") (not (hasSuffix "/" .url)) -}}
{{- fail (printf "xproject: repositories %s is repo-creds, so its url %s must end with / (credentials go to every repository whose URL starts with it)" $repository .url) -}}
{{- end -}}
{{- range $key, $value := merge (dict "url" .url) (.spec | default dict) -}}
{{- if has $key $credentials -}}
{{- fail (printf "xproject: repositories %s carries the credential %s in spec; credentials come only through externalSecret" $repository $key) -}}
{{- end -}}
{{- if and (regexMatch "^[a-zA-Z][a-zA-Z0-9+.-]*://[^/@]*@" $value) (not (regexMatch "^ssh://[^/@:]+@" $value)) -}}
{{- fail (printf "xproject: repositories %s has credentials in the URL of %s; credentials come only through externalSecret" $repository $key) -}}
{{- end -}}
{{- end -}}
{{- if hasKey (.spec | default dict) "url" -}}
{{- fail (printf "xproject: repositories %s sets url in spec; use its url" $repository) -}}
{{- end -}}
{{- if hasKey (.spec | default dict) "project" -}}
{{- fail (printf "xproject: repositories %s sets project in spec; the chart scopes a repository to the AppProject" $repository) -}}
{{- end -}}
{{- end -}}

{{- /* extraManifests: no Secret, credentials come only through a store */ -}}
{{- range $v.extraManifests -}}
{{- $manifest := include "xproject.render" (dict "value" . "context" $) | fromYaml -}}
{{- if eq ($manifest.kind | default "") "Secret" -}}
{{- fail (printf "xproject: extraManifests has the Secret %s; credentials come only through a store (an ExternalSecret)" ($manifest.metadata | default dict).name) -}}
{{- end -}}
{{- end -}}
{{- end -}}

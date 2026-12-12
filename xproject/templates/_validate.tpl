{{/*
Checks across values that values.schema.json cannot express. Every failure names the value.
*/}}
{{- define "xproject.validate" -}}
{{- $v := .Values -}}

{{- /* required */ -}}
{{- if not $v.project -}}
{{- fail "xproject: project is required" -}}
{{- end -}}

{{- /* tiers: unique, an environment's name in one only */ -}}
{{- $tierNames := list -}}
{{- $tierOf := dict -}}
{{- range $v.tiers -}}
{{- $tier := .name -}}
{{- if has $tier $tierNames -}}
{{- fail (printf "xproject: tiers lists %s twice" $tier) -}}
{{- end -}}
{{- $tierNames = append $tierNames $tier -}}
{{- range .environments -}}
{{- if hasKey $tierOf . -}}
{{- fail (printf "xproject: tiers lists the environment %s in both %s and %s" . (get $tierOf .) $tier) -}}
{{- end -}}
{{- $_ := set $tierOf . $tier -}}
{{- end -}}
{{- end -}}

{{- /* environments: unique, each in a tier; a namespace is a DNS label, so it fits 63 characters */ -}}
{{- $environments := list -}}
{{- $namespaceTier := dict -}}
{{- range $v.environments -}}
{{- if has .name $environments -}}
{{- fail (printf "xproject: environments lists %s twice" .name) -}}
{{- end -}}
{{- $environments = append $environments .name -}}
{{- if not (hasKey $tierOf .name) -}}
{{- fail (printf "xproject: the environment %s is in no tier of tiers (%s)" .name (join ", " $tierNames)) -}}
{{- end -}}
{{- $namespace := include "xproject.namespace" (list $ .name) -}}
{{- if gt (len $namespace) 63 -}}
{{- fail (printf "xproject: the namespace %s (environment %s) is longer than 63 characters; shorten project or the environment's name" $namespace .name) -}}
{{- end -}}
{{- $_ := set $namespaceTier $namespace (get $tierOf .name) -}}
{{- /* no hook annotation: Argo CD would run the namespace as a hook, deleted and recreated by
its delete policy, Prune=false,Delete=false notwithstanding */ -}}
{{- range $key, $_ := merge (deepCopy (.annotations | default dict)) (deepCopy ($v.environmentDefaults.annotations | default dict)) -}}
{{- if or (hasPrefix "argocd.argoproj.io/hook" $key) (hasPrefix "helm.sh/hook" $key) -}}
{{- fail (printf "xproject: the namespace %s gets the hook annotation %s; Argo CD would delete it by the hook's delete policy" $namespace $key) -}}
{{- end -}}
{{- /* nor the unlock annotation: in values it would switch the deletion guard off for good,
deleting is a step taken by hand */ -}}
{{- if and $v.protection.enabled (eq $key $v.protection.annotationKey) -}}
{{- fail (printf "xproject: the namespace %s gets %s from values, which would lift its deletion guard for good; annotate it by hand when deleting it" $namespace $key) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- /* appFactory: an entry for every tier with environments, and only for such a tier */ -}}
{{- $tiers := include "xproject.tiers" $ | fromJsonArray -}}
{{- range $tier, $_ := $v.appFactory -}}
{{- if not (has $tier $tiers) -}}
{{- fail (printf "xproject: appFactory.%s has no AppProject to set: no environment is in the tier %s" $tier $tier) -}}
{{- end -}}
{{- end -}}
{{- range $tiers -}}
{{- if not (hasKey ($v.appFactory | default dict) .) -}}
{{- fail (printf "xproject: the tier %s has environments but no appFactory.%s (its AppProject)" . .) -}}
{{- end -}}
{{- end -}}

{{- /* labels: one key per value */ -}}
{{- $labelKeys := list -}}
{{- range $field := list "project" "tier" "environment" -}}
{{- with index $v.labelKeys $field -}}
{{- if has . $labelKeys -}}
{{- fail (printf "xproject: labelKeys.%s repeats the key %s of another labelKeys field" $field .) -}}
{{- end -}}
{{- $labelKeys = append $labelKeys . -}}
{{- end -}}
{{- end -}}

{{- /* each tier's AppProject */ -}}
{{- $credentials := list "username" "password" "sshPrivateKey" "githubAppPrivateKey" "tlsClientCertKey" "bearerToken" "gcpServiceAccountKey" -}}
{{- $appProjects := dict -}}
{{- $secrets := dict -}}
{{- $repoCreds := dict -}}
{{- range $tier := $tiers -}}
{{- $appFactory := index $v.appFactory $tier | default dict -}}
{{- $name := include "xproject.appProject" (list $ $tier) -}}

{{- /* names: unique across tiers, within 63 characters */ -}}
{{- if gt (len $name) 63 -}}
{{- fail (printf "xproject: the AppProject name %s (tier %s) is longer than 63 characters; shorten project or appFactory.%s.name" $name $tier $tier) -}}
{{- end -}}
{{- if hasKey $appProjects $name -}}
{{- fail (printf "xproject: the tiers %s and %s both name their AppProject %s; set appFactory.<tier>.name apart" (get $appProjects $name) $tier $name) -}}
{{- end -}}
{{- $_ := set $appProjects $name $tier -}}

{{- /* destinations: Argo CD refuses an AppProject that lists one twice */ -}}
{{- $seen := list -}}
{{- $destinations := list -}}
{{- range $namespace, $namespaceOf := $namespaceTier -}}
{{- if eq $namespaceOf $tier -}}
{{- $destinations = append $destinations (dict "server" $v.argocd.destinationServer "namespace" $namespace) -}}
{{- end -}}
{{- end -}}
{{- range concat $destinations ($appFactory.destinations | default list) -}}
{{- $namespace := .namespace | default "" -}}
{{- range $field, $target := pick . "server" "name" -}}
{{- $key := printf "%s %s %s" $field $target $namespace -}}
{{- if has $key $seen -}}
{{- fail (printf "xproject: the AppProject %s lists the destination %s %s, namespace %s, twice (the tier's namespaces are destinations already)" $name $field $target $namespace) -}}
{{- end -}}
{{- $seen = append $seen $key -}}
{{- end -}}
{{- end -}}

{{- /* an extra destination never reaches a namespace of the project's outside the tier: another
tier's, or one of an environment not in values (another tool's, e.g. a namespace <project>-sit
when tiers has no sit) */ -}}
{{- range $appFactory.destinations -}}
{{- $namespace := .namespace | default "" -}}
{{- $other := get $namespaceTier $namespace -}}
{{- if and $other (ne $other $tier) -}}
{{- fail (printf "xproject: appFactory.%s.destinations lists %s, the namespace of the tier %s" $tier $namespace $other) -}}
{{- end -}}
{{- if and (hasPrefix (printf "%s-" $v.project) $namespace) (not $other) -}}
{{- fail (printf "xproject: appFactory.%s.destinations lists %s, a namespace of the project %s that is none of its environments" $tier $namespace $v.project) -}}
{{- end -}}
{{- end -}}

{{- /* members get a role only with actions to allow */ -}}
{{- if and $appFactory.members (not $v.memberRole.actions) -}}
{{- fail (printf "xproject: memberRole.actions is empty, so the members of %s would get a role that allows nothing" $name) -}}
{{- end -}}

{{- /* repositories: unique Secret names, no credentials in values, repo-creds bounded by a trailing / */ -}}
{{- range $appFactory.repositories -}}
{{- $repository := .name -}}
{{- $secret := printf "%s-%s" $name $repository -}}
{{- if hasKey $secrets $secret -}}
{{- fail (printf "xproject: the repository Secret %s comes twice (AppProject %s, repositories %s)" $secret $name $repository) -}}
{{- end -}}
{{- $_ := set $secrets $secret true -}}
{{- if and (eq .secretType "repo-creds") (not (hasSuffix "/" .url)) -}}
{{- fail (printf "xproject: %s repositories %s is repo-creds, so its url %s must end with / (credentials go to every repository whose URL starts with it)" $name $repository .url) -}}
{{- end -}}
{{- if eq .secretType "repo-creds" -}}
{{- if hasKey $repoCreds .url -}}
{{- fail (printf "xproject: %s repositories %s is repo-creds for %s, as in %s; Argo CD cannot scope repo-creds and would use either, so keep one" $name $repository .url (get $repoCreds .url)) -}}
{{- end -}}
{{- $_ := set $repoCreds .url $name -}}
{{- end -}}
{{- range $key, $value := merge (dict "url" .url) (.spec | default dict) -}}
{{- if has $key $credentials -}}
{{- fail (printf "xproject: %s repositories %s carries the credential %s in spec; credentials come only through externalSecret" $name $repository $key) -}}
{{- end -}}
{{- if and (regexMatch "^[a-zA-Z][a-zA-Z0-9+.-]*://[^/@]*@" $value) (not (regexMatch "^ssh://[^/@:]+@" $value)) -}}
{{- fail (printf "xproject: %s repositories %s has credentials in the URL of %s; credentials come only through externalSecret" $name $repository $key) -}}
{{- end -}}
{{- end -}}
{{- if hasKey (.spec | default dict) "url" -}}
{{- fail (printf "xproject: %s repositories %s sets url in spec; use its url" $name $repository) -}}
{{- end -}}
{{- if hasKey (.spec | default dict) "project" -}}
{{- fail (printf "xproject: %s repositories %s sets project in spec; the chart scopes a repository to the AppProject" $name $repository) -}}
{{- end -}}
{{- $chartKeys := concat (list "url" "project") (keys (.spec | default dict)) -}}
{{- range $key, $_ := (.externalSecret | default dict).data -}}
{{- if has $key $chartKeys -}}
{{- fail (printf "xproject: %s repositories %s writes %s from externalSecret.data; that key is the chart's (url, project, spec)" $name $repository $key) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- /* extraManifests: no Secret, credentials come only through a store. Every document of an
entry, split as Helm splits a template's output, and every item of a List */ -}}
{{- range $v.extraManifests -}}
{{- range $document := regexSplit "(?:^|\\s*\\n)---\\s*" (include "xproject.render" (dict "value" . "context" $)) -1 -}}
{{- $manifest := fromYaml $document -}}
{{- $manifests := list $manifest -}}
{{- if kindIs "slice" $manifest.items -}}
{{- $manifests = concat $manifests $manifest.items -}}
{{- end -}}
{{- range $manifests -}}
{{- if and (kindIs "map" .) (eq (.kind | default "") "Secret") -}}
{{- fail (printf "xproject: extraManifests has the Secret %s; credentials come only through a store (an ExternalSecret)" (.metadata | default dict).name) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

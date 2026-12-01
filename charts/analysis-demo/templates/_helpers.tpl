{{/*
podinfo サブチャートの fullname。Deployment の名前とセレクターのラベルに使われる
*/}}
{{- define "analysis-demo.podinfoName" -}}
{{- required "podinfo.fullnameOverride is required" .Values.podinfo.fullnameOverride }}
{{- end }}

{{- define "analysis-demo.selectorLabels" -}}
app.kubernetes.io/name: {{ include "analysis-demo.podinfoName" . }}
{{- end }}

{{- define "analysis-demo.labels" -}}
{{ include "analysis-demo.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end }}

{{/*
smoke test の Job の spec。PostSync フックと AnalysisTemplate で同じものを使い、当てる Service だけを変える
引数: (dict "root" $ "service" "<Service 名>")
*/}}
{{- define "analysis-demo.smokeTestJobSpec" -}}
{{- $root := .root -}}
backoffLimit: 0
# 接続が止まったときに sync や AnalysisRun が Running のまま残らないよう、上限を置く
activeDeadlineSeconds: 300
template:
  metadata:
    labels:
      app.kubernetes.io/name: {{ include "analysis-demo.podinfoName" $root }}-smoke-test
  spec:
    restartPolicy: Never
    securityContext:
      runAsNonRoot: true
      runAsUser: 100
      seccompProfile:
        type: RuntimeDefault
    containers:
      - name: smoke-test
        image: "{{ $root.Values.smokeTest.image.repository }}:{{ $root.Values.smokeTest.image.tag }}"
        command:
          - sh
          - -c
          - |
            url=http://{{ .service }}:{{ $root.Values.service.port }}/
            fail=0
            for i in $(seq 1 {{ $root.Values.smokeTest.requests }}); do
              # Service の向き先が切り替わる間は接続できない（000）ことがあるので、それだけは3回までやり直す。
              # 4xx/5xx はアプリの応答なので、やり直さずにそのまま判定する
              for try in 1 2 3 4; do
                code=$(curl -s --connect-timeout 2 --max-time 5 -o /dev/null -w '%{http_code}' "$url")
                [ "$code" != "000" ] && break
                sleep 1
              done
              echo "request $i: $code"
              case "$code" in
                2*) ;;
                *) fail=1 ;;
              esac
            done
            exit $fail
        # Job でもプローブを1つ求めるポリシー（require-pod-probes）があるため、常に成功する readinessProbe を置く
        readinessProbe:
          exec:
            command:
              - "true"
        resources:
          requests:
            cpu: 10m
            memory: 16Mi
          limits:
            memory: 32Mi
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop:
              - ALL
{{- end }}

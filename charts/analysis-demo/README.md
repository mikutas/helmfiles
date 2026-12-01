# analysis-demo

同じ smoke test の Job を、Argo CD の PostSync フックで流す場合と、Argo Rollouts の Analysis（Job プロバイダ）で流す場合を比べるデモ。

| Application | smoke test を流す場所 | 当てる Service |
| --- | --- | --- |
| `demo-postsync` | PostSync フックの Job | `demo-postsync-stable` |
| `demo-analysis` | Rollout の `analysis` ステップ | `demo-analysis-canary` |

Rollout の steps は `setWeight: 20` → `pause: 30s` →（`demo-analysis` だけ）`analysis` → `setWeight: 60` → `pause: 30s`。trafficRouting は使わず、レプリカ数（5）で比率を作る。

## 前提

- Argo CD（`apps/argo-cd`）と Argo Rollouts（`apps/argo-rollouts`）が入っている。
- 両方の Application は自動 sync を切ってある。sync は手で行う。
- Rollout の step と AnalysisRun は、Argo CD に入っている rollout-extension の Rollout の画面で見る。

## 手順

1. 両方の Application を sync し、正常な版を入れる。
2. `apps/demo-postsync/demo-postsync/values.yaml` と `apps/demo-analysis/demo-analysis/values.yaml` の `podinfo.faults.error` を `true` にして push し、両方を sync する。podinfo が `--random-error` 付きで起動し、一部のリクエストに 4xx/5xx を返す。
3. `demo-postsync`：Rollout が 100% まで進んだあと（sync から約2分）に PostSync の Job が失敗し、sync が Failed になる。Application の health は Healthy のままで、壊れた版が5つとも残る。
4. `demo-analysis`：20% の段階（sync から約1分）で AnalysisRun の Job が失敗し、Rollout が abort して Degraded になる。Pod は5つとも stable の版に戻る。sync はフックがないので Succeeded のままで、失敗は Application の health（Degraded）に出る。
5. `podinfo.faults.error` を `false` に戻して push し、両方を sync する。`demo-analysis` は stable の版と同じ spec に戻るので、steps を踏まずにすぐ Healthy になる。`demo-postsync` は直した版を canary で進め直す。

## 補足

- Argo CD は PostSync フックの前に、Rollout が Suspended（pause 中）や Progressing の間は待つ。そのため PostSync は新しい版が stable になってから走る。
- 手順5の `demo-postsync` は、PostSync の Job が前の版の Pod の終了と重なり、壊れた版の Pod に当たって Failed になることがある。もう一度 sync すると通る。
- `--random-error` は `/healthz` と `/readyz` にも効くので、プローブが落ちて Pod がまれに再起動・Not Ready になることがある。
- smoke test は、接続できなかったリクエスト（`000`）だけを3回までやり直す。PostSync の Job は Service の向き先が切り替わった直後に走るので、やり直さないと正常な版でも落ちることがあるため。

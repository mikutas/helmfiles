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

## 手順

1. 両方の Application を sync し、正常な版を入れる。
2. `apps/demo-postsync/demo-postsync/values.yaml` と `apps/demo-analysis/demo-analysis/values.yaml` の `podinfo.faults.error` を `true` にして push し、両方を sync する。podinfo が `--random-error` 付きで起動し、一部のリクエストに 4xx/5xx を返す。
3. `demo-postsync`：Rollout が 100% まで進んだあとに PostSync の Job が失敗し、sync が Failed になる。壊れた版は残る。
4. `demo-analysis`：20% の段階で AnalysisRun の Job が失敗し、Rollout が abort して Degraded になる。トラフィックは stable の版に戻る。
5. `podinfo.faults.error` を `false` に戻して push し、両方を sync する。`demo-analysis` は abort した状態なので、Rollout の画面（rollout-extension）か `kubectl argo rollouts retry rollout demo-analysis -n demo-analysis` で再開する。

## 補足

- Argo CD は PostSync フックの前に、Rollout が Suspended（pause 中）や Progressing の間は待つ。そのため PostSync は新しい版が stable になってから走る。
- `--random-error` は `/healthz` と `/readyz` にも効くので、プローブが落ちて Pod がまれに再起動・Not Ready になることがある。

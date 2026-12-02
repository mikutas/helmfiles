# analysis-demo

同じ smoke test の Job を、Argo CD の PostSync フックで流す場合と、Argo Rollouts の Analysis（Job プロバイダ）で流す場合を比べるデモ。

| Application | smoke test を流す場所 | 当てる Service |
| --- | --- | --- |
| `demo-postsync` | PostSync フックの Job | `demo-postsync-stable` |
| `demo-analysis` | Rollout の `analysis` ステップ | `demo-analysis-canary` |

Rollout の steps は `setWeight: 20` → `pause: 30s` →（`demo-analysis` だけ）`analysis` → `setWeight: 60` → `pause: 30s`。trafficRouting は使わず、レプリカ数（5）で比率を作る。

## 前提

- Argo CD（`apps/argo-cd`）と Argo Rollouts（`apps/argo-rollouts`）が入っている。
- 両方の Application は、`apps/demo-*` を拾うデモ用の ApplicationSet（`charts/appsets/templates/demo.yaml`）が作る。作成だけ（create-only）なので、作ったあとに `argocd app set` で変えた spec は戻されない。
- 両方の Application は自動 sync を切ってある。sync は手で行う。
- `argocd` CLI でログインしてある（`just argocd-login`）。
- Rollout の step と AnalysisRun は、Argo CD に入っている rollout-extension の Rollout の画面で見る。

## 壊れた版の選び方

壊れた版を流すかは、git ではなく Application の plugin env `FAULTS_ERROR` で選ぶ。デモのたびに values を書き換えて push しなくて済むようにするため。helmfile は各 Application のディレクトリ（`apps/demo-*/demo-*/`）の `faults.yaml.gotmpl` でこの値を読み、`"true"` のときだけ `podinfo.faults.error` を true にする。podinfo は `--random-error` 付きで起動し、一部のリクエストに 4xx/5xx を返す。

壊れた版を選んでいるあいだは、その状態が git ではなく Application に載る。デモを終えたら手順3で外す。

## 手順

1. 正常な版を入れる。前回のデモで手順3を飛ばしていても正常な版になるよう、先に `FAULTS_ERROR` を外す（付いていなければ何もしない）。

   ```sh
   for app in demo-postsync demo-analysis; do argocd app unset "$app" --plugin-env FAULTS_ERROR; done
   argocd app sync demo-postsync demo-analysis --async
   ```

2. 壊れた版を入れる。

   ```sh
   for app in demo-postsync demo-analysis; do argocd app set "$app" --plugin-env FAULTS_ERROR=true; done
   argocd app sync demo-postsync demo-analysis --async
   ```

   - `demo-postsync`：Rollout が 100% まで進んだあと（sync から約2分）に PostSync の Job が失敗し、sync が Failed になる。Application の health は Healthy のままで、壊れた版が5つとも残る。
   - `demo-analysis`：20% の段階（sync から約1分）で AnalysisRun の Job が失敗し、Rollout が abort して Degraded になる。Pod は5つとも stable の版に戻る。sync はフックがないので Succeeded のままで、失敗は Application の health（Degraded）に出る。

3. 正常な版に戻す。

   ```sh
   for app in demo-postsync demo-analysis; do argocd app unset "$app" --plugin-env FAULTS_ERROR; done
   argocd app sync demo-postsync demo-analysis --async
   ```

   `demo-analysis` は stable の版と同じ spec に戻るので、steps を踏まずにすぐ Healthy になる。`demo-postsync` は直した版を canary で進め直す。

## 補足

- sync に `--async` を付けるのは、`argocd app sync` が複数の Application を1つずつ sync して完了を待ち、1つが失敗するとそこで終わるため。付けないと、手順2で `demo-postsync` の PostSync が失敗したところで止まり、`demo-analysis` が sync されない。進み具合は Argo CD の画面で見る。
- Argo CD は PostSync フックの前に、Rollout が Suspended（pause 中）や Progressing の間は待つ。そのため PostSync は新しい版が stable になってから走る。
- 手順3の `demo-postsync` は、PostSync の Job が前の版の Pod の終了と重なり、壊れた版の Pod に当たって Failed になることがある。もう一度 sync すると通る。
- `--random-error` は `/healthz` と `/readyz` にも効くので、プローブが落ちて Pod がまれに再起動・Not Ready になることがある。
- smoke test は、接続できなかったリクエスト（`000`）だけを3回までやり直す。PostSync の Job は Service の向き先が切り替わった直後に走るので、やり直さないと正常な版でも落ちることがあるため。
- 手元で描画を確かめるときは、`ARGOCD_ENV_FAULTS_ERROR=true just template demo-postsync/demo-postsync` のように環境変数を付ける。

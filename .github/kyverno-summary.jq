# reusable-kyverno.yml の Job Summary 用。kyverno apply --policy-report --output-format json の出力を、
# PR で増えた違反と前からある違反に分けて Markdown の表にする。
# PR 側のレポートがなければその旨だけを、main 側がなければ注記を出す。
# 入力：--arg dir（変更したディレクトリ）、--slurpfile pr（PR の描画結果のレポート）、--slurpfile base（main の描画結果のレポート）
# --arg format annotations を足すと、Markdown の代わりに、PR で増えた違反を ::warning:: のワークフローコマンドで出す。
# check run の注釈になり、PR の画面と API（check-runs/{id}/annotations）で読める。注釈は1ステップ10件までなので、
# 11件以上なら9件と「残りはジョブのサマリー」の1件にする
# 手元で試す：jq -n -r --arg dir apps/x --slurpfile pr pr.json --slurpfile base main.json -f .github/kyverno-summary.jq

def viol: [.[] | .results[]? | select(.result == "fail" or .result == "warn" or .result == "error")];
# message も含める。同じポリシー・リソースでも、違反の中身が変われば「PR で増えた違反」に出す
def key: .resources[0] as $r | [.policy, (.rule // ""), $r.kind, ($r.namespace // ""), $r.name, (.message // "")] | join("|");
def esc: tostring | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;") | gsub("\\|"; "\\|") | gsub("\n"; " ");
def row: .resources[0] as $r | "| \(.result) | \($r.kind) \($r.namespace // "-")/\($r.name) | \(.policy) | \(.message | esc) |";
# ワークフローコマンドの値のエスケープ。data は % と改行、プロパティ（title）はさらに : と ,
def cmddata: tostring | gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A");
def cmdprop: cmddata | gsub(":"; "%3A") | gsub(","; "%2C");
def annotation($dir): .resources[0] as $r |
  "::warning title=\("Kyverno \(.result): \(.policy) (\($dir))" | cmdprop)::\("\($r.kind) \($r.namespace // "-")/\($r.name): \(.message // "")" | cmddata)";
def annotations($dir): if length <= 10 then .[] | annotation($dir) else
  (.[:9][] | annotation($dir)),
  "::warning title=\("Kyverno (\($dir))" | cmdprop)::\("PR で増えた違反はほかに \(length - 9) 件ある。ジョブのサマリーを見る" | cmddata)"
  end;
def table: if length == 0 then "なし" else
  ("| 結果 | リソース | ポリシー | メッセージ |", "|---|---|---|---|",
   (sort_by(.resources[0].namespace // "", .resources[0].kind, .resources[0].name, .policy)[] | row))
  end;
($ARGS.named.format // "summary") as $format |
if ($pr | length) == 0 then
  if $format == "annotations" then empty else
  "## Kyverno: \($dir)",
  "",
  "レポートが出なかった（当たるリソースがないか、kyverno apply (json) が失敗した）。ログを見る。"
  end
else
($base | viol | map(key)) as $basekeys
| ($pr | viol) as $all
| ($all | map(select(key | IN($basekeys[]) | not))) as $new
| ($all | map(select(key | IN($basekeys[])))) as $old
| if $format == "annotations" then
  $new | sort_by(.resources[0].namespace // "", .resources[0].kind, .resources[0].name, .policy) | annotations($dir)
  else
  "## Kyverno: \($dir)",
  "",
  "PR で増えた違反 \($new | length) 件、前からある違反 \($old | length) 件",
  "",
  (if ($base | length) == 0 then "main のレポートがないので、すべての違反を「PR で増えた違反」に入れている。", "" else empty end),
  "### PR で増えた違反",
  "",
  ($new | table),
  "",
  "<details><summary>前からある違反（\($old | length) 件）</summary>",
  "",
  ($old | table),
  "",
  "</details>"
  end
end

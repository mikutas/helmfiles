# reusable-kyverno.yml の Job Summary 用。kyverno apply --policy-report --output-format json の出力を、
# PR で増えた違反と前からある違反に分けて Markdown の表にする。
# 入力：--arg dir（変更したディレクトリ）、--slurpfile pr（PR の描画結果のレポート）、--slurpfile base（main の描画結果のレポート）
# 手元で試す：jq -n -r --arg dir apps/x --slurpfile pr pr.jsonl --slurpfile base main.jsonl -f .github/kyverno-summary.jq

def viol: [.[] | .results[]? | select(.result == "fail" or .result == "warn" or .result == "error")];
def key: [.policy, (.rule // ""), .resources[0].kind, (.resources[0].namespace // ""), .resources[0].name] | join("|");
def esc: tostring | gsub("\\|"; "\\|") | gsub("\n"; " ");
def row: "| \(.result) | \(.resources[0].kind) \(.resources[0].namespace // "-")/\(.resources[0].name) | \(.policy) | \(.message | esc) |";
def table: if length == 0 then "なし" else
  ("| 結果 | リソース | ポリシー | メッセージ |", "|---|---|---|---|",
   (sort_by(.resources[0].namespace // "", .resources[0].kind, .resources[0].name, .policy)[] | row))
  end;
($base | viol | map(key)) as $basekeys
| ($pr | viol) as $all
| ($all | map(select(key as $k | $basekeys | index($k) | not))) as $new
| ($all | map(select(key as $k | $basekeys | index($k)))) as $old
| "## Kyverno: \($dir)",
  "",
  "PR で増えた違反 \($new | length) 件、前からある違反 \($old | length) 件",
  "",
  "### PR で増えた違反",
  "",
  ($new | table),
  "",
  "<details><summary>前からある違反（\($old | length) 件）</summary>",
  "",
  ($old | table),
  "",
  "</details>"

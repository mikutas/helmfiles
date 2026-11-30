# reusable-kyverno.yml の Job Summary 用。kyverno apply --policy-report --output-format json の出力を、
# PR で増えた違反と前からある違反に分けて Markdown の表にする。
# 入力：--arg dir（変更したディレクトリ）、--arg note（表の前に出す注記。空なら出さない）、--slurpfile pr（PR の描画結果のレポート）、--slurpfile base（main の描画結果のレポート）
# 手元で試す：jq -n -r --arg dir apps/x --arg note '' --slurpfile pr pr.jsonl --slurpfile base main.jsonl -f .github/kyverno-summary.jq

def viol: [.[] | .results[]? | select(.result == "fail" or .result == "warn" or .result == "error")];
# message も含める。同じポリシー・リソースでも、違反の中身が変われば「PR で増えた違反」に出す
def key: [.policy, (.rule // ""), .resources[0].kind, (.resources[0].namespace // ""), .resources[0].name, (.message // "")] | join("|");
def esc: tostring | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;") | gsub("\\|"; "\\|") | gsub("\n"; " ");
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
  (if $note != "" then $note, "" else empty end),
  "### PR で増えた違反",
  "",
  ($new | table),
  "",
  "<details><summary>前からある違反（\($old | length) 件）</summary>",
  "",
  ($old | table),
  "",
  "</details>"

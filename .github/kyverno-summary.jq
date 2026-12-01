# reusable-kyverno.yml の「Job Summary」と「Report to check run」用。kyverno apply --policy-report --output-format json の出力を、
# PR で増えた違反と前からある違反に分ける。
# 既定では Markdown の表（ジョブのサマリー用。人が画面で読む）を出す。
# Markdown では、PR 側のレポートがなければその旨だけを、main 側がなければ注記を出す。
# --arg format json を足すと、同じ分け方の違反を、加工しない JSON（ジョブの check run の output.text 用。エージェントが API で読む）で出す。
# 形は {dir, report, base_report, new_count, old_count, new, old}。PR 側のレポートがなければ {dir, report: false} だけ、
# main 側がなければ base_report が false。text も 65535 字までなので、UTF-8 で 60000 バイトを超えるなら
# old を、まだ超えるなら new も省き（null にし）、件数だけを残す。
# 入力：--arg dir（変更したディレクトリ）、--slurpfile pr（PR の描画結果のレポート）、--slurpfile base（main の描画結果のレポート）
# 手元で試す：jq -n -r --arg dir apps/x --slurpfile pr pr.json --slurpfile base main.json [--arg format json] -f .github/kyverno-summary.jq

def viol: [.[] | .results[]? | select(.result == "fail" or .result == "warn" or .result == "error")];
# message も含める。同じポリシー・リソースでも、違反の中身が変われば「PR で増えた違反」に出す
def key: .resources[0] as $r | [.policy, (.rule // ""), $r.kind, ($r.namespace // ""), $r.name, (.message // "")] | join("|");
def esc: tostring | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;") | gsub("\\|"; "\\|") | gsub("\n"; " ");
def row: .resources[0] as $r | "| \(.result) | \($r.kind) \($r.namespace // "-")/\($r.name) | \(.policy) | \(.message | esc) |";
def table: if length == 0 then "なし" else
  ("| 結果 | リソース | ポリシー | メッセージ |", "|---|---|---|---|",
   (sort_by(.resources[0].namespace // "", .resources[0].kind, .resources[0].name, .policy)[] | row))
  end;
def fit: if (tojson | utf8bytelength) <= 60000 then . else .old = null | if (tojson | utf8bytelength) <= 60000 then . else .new = null end end;
($ARGS.named.format // "markdown") as $format |
if $format == "json" then
  if ($pr | length) == 0 then {dir: $dir, report: false} | tojson else
  ($base | viol | map(key)) as $basekeys
  | ($pr | viol) as $all
  | ($all | map(select(key | IN($basekeys[]) | not))) as $new
  | ($all | map(select(key | IN($basekeys[])))) as $old
  | {dir: $dir, report: true, base_report: (($base | length) > 0),
     new_count: ($new | length), old_count: ($old | length), new: $new, old: $old}
  | fit | tojson
  end
elif ($pr | length) == 0 then
  "## Kyverno: \($dir)",
  "",
  "レポートが出なかった（当たるリソースがないか、kyverno apply (json) が失敗した）。ログを見る。"
else
($base | viol | map(key)) as $basekeys
| ($pr | viol) as $all
| ($all | map(select(key | IN($basekeys[]) | not))) as $new
| ($all | map(select(key | IN($basekeys[])))) as $old
| "## Kyverno: \($dir)",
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

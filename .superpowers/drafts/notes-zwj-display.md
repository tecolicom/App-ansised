# ZWJ 絵文字シーケンスの表示に関するメモ

2026-12-01 の調査結果。ansised.pod から ZWJ の例を外したので、知見をここに残す。

## less が ZWJ を表示しない

- less 713 は `-r` / `-R` を指定しても ZWJ (U+200D) を出力から取り除く。
  そのため 👨‍👩‍👧‍👦 は 4 つの独立した絵文字として表示される。perldoc も
  less を使うので同様。`cat` で端末に直接出せば正しく表示される。
- これは less の仕様。less(1) より:
  "By default, emoji modifiers, components and variation selectors are
  deleted because many terminals do not display them correctly."
  ZWJ は Emoji_Component に含まれる。
- `LESSUTFCHARDEF` で ZWJ を結合文字 (幅ゼロ) として扱わせると出力される。

      export LESSUTFCHARDEF=200d:c

## less と ansicolumn の幅の不一致

- `LESSUTFCHARDEF=200d:c` にしても、less は ZWJ の後の絵文字をそれぞれ幅 2 と
  数える (👨‍👩‍👧‍👦 = 8 桁)。端末が合成表示すると実際は 2 桁。
- Text::VisualWidth::PP (ansicolumn, nup) は ZWJ 直後の文字を幅 0 と数えるので
  2 桁。合成表示する端末とは一致する。
- この差のため、nup の出力を less で横スクロールすると、ZWJ 絵文字を含む行だけ
  位置がずれる (枠線が `||` のように崩れる)。
- `LESSUTFCHARDEF` は文字ごとの種類指定しかできず、「ZWJ の後の絵文字は幅 0」
  という文脈依存の規則は書けない。直すには less 側で書記素クラスタ
  (UAX #29 GB11) 単位の幅計算が必要。端末ごとに表示が違うので設定可能にする
  必要もある。upstream (gwsw/less) への要望が既にあるかは未調査。

## Text::VisualWidth::PP 0.09 の問題

- ZWJ 直後の文字を、絵文字でなくても幅 0 と数える
  (`(?<!\N{U+200D})`、PP.pm の WIDTH_RE)。
- 例: vwidth("a\x{200d}b") = 1、vwidth("[\x{200d}]") = 1 (端末では 2)。
- 直すなら、幅 0 にするのを ZWJ 直後の Extended_Pictographic に限るのがよい。

## 結合文字の幅 (参考)

- Text::ANSI::Fold は `\X` 単位で扱うので結合文字は分断しない。
- ハングル結合字母 (ᄒ+ᅡ+ᆫ) は ansi_width が 4 を返す (端末では 2)。
- 結合文字の途中に ANSI シーケンスが入ると (e + \e[31m + U+0301 + \e[m)、
  ansi_width が 2 を返し、ansi_substr(…, 0, 1) は結合文字を落とす。
